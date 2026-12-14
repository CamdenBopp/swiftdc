import Darwin
import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A struct's or enum's instance member takes `self` in x20 only by
/// address, when it is mutating or the type is resilient or address-only;
/// otherwise `self` is its words after the formals and x20 is the caller's.
/// An import from a library the program brings says none of that, and what
/// the caller wrote to x20 was still named the receiver: an address kept
/// there across `r.scaled(3)` read as `scaled(self: <that address>, 3)`.
/// foreignvalueself.swift states each body's true behaviour.
private let foreignValueSelfFixtures = [
    "Fixtures/Sample/libForeignValueSelf.dylib",
    "Fixtures/Sample/libForeignValueSelf.opt.dylib",
    "Fixtures/Sample/libForeignValueSelf.size.dylib",
]

/// Every entry point's functions for one image: the listing, the array
/// path, filtered runs, the streamed path and per-function analysis.
private func everyEntryPoint(_ path: String) async throws -> [[DisassembledFunction]] {
    let image = try BinaryLoader.load(path: path)
    let listing = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let array = await withStableDependencies { await Disassembler().disassemble(machO: image) }
    let filteredSwift = try await withStableDependencies {
        try await Disassembler().disassemble(path: path, functionFilter: "ForeignValueSelf.")
    }
    let filteredVeneer = try await withStableDependencies {
        try await Disassembler().disassemble(path: path, functionFilter: "foreign_value_self_")
    }
    let streamed = await withStableDependencies {
        await Disassembler().disassembleStreaming(machO: image, transform: { $0 })
    }
    let each = await withStableDependencies {
        await Disassembler().analyzeEachFunction(at: Set(array.map(\.startAddress)), in: image, transform: { $0 })
    }
    return [listing, array, filteredSwift + filteredVeneer, streamed, Array(each.values)]
}

private func call(to callee: String, in function: DisassembledFunction) throws -> Instruction {
    try #require(function.instructions.first { DisassembledFunction.calleeName(of: $0)?.contains(callee) == true },
                 Comment(rawValue: function.renderPseudo()))
}

@Test func foreignValueSelfBodiesHaveANativeOracleIfPresent() throws {
    for path in foreignValueSelfFixtures where FileManager.default.fileExists(atPath: path) {
        let library = try #require(dlopen(path, RTLD_NOW | RTLD_LOCAL), "\(path)")
        defer { dlclose(library) }
        typealias Entry = @convention(c) () -> Int64
        let entry = try #require(dlsym(library, "foreign_value_self_oracle"), "\(path)")
        #expect(unsafeBitCast(entry, to: Entry.self)() == 1, "\(path)")
    }
}

/// The veneer keeps a frame slot's address in x20 and passes the Reading's
/// word in x1: the call has one formal, 3, and a receiver nothing proves.
@Test func anAddressKeptInX20IsNoReceiverOfAnotherModulesValueMemberIfPresent() async throws {
    for path in foreignValueSelfFixtures where FileManager.default.fileExists(atPath: path) {
        for functions in try await everyEntryPoint(path) {
            let function = try #require(functions.first { $0.symbol == "_foreign_value_self_parked_address" }, "\(path)")
            let site = try call(to: "Reading.scaled", in: function)
            #expect(site.callSelf == "?", Comment(rawValue: "\(path)\n" + function.renderPseudo()))
            #expect(site.callArguments == ["3"], Comment(rawValue: "\(path)\n" + function.renderPseudo()))
            for text in [function.renderPseudo(), function.renderStructured()] {
                #expect(text.contains("Reading.scaled(self: ?, 3)"), Comment(rawValue: "\(path)\n" + text))
            }
        }
    }
}

/// Two more authored bodies, each one step from a proof. In the first the
/// register `self` would be in holds the result of the call before, which
/// returns a Reading directly: not left over, and not a type returned
/// through an address. In the second that register is written after a call
/// that returns nothing. Both read x20 afterwards, so it is their own.
@Test func anAddressWrittenToX20BesideAByValueSelfIsNoReceiverIfPresent() async throws {
    for path in foreignValueSelfFixtures where FileManager.default.fileExists(atPath: path) {
        for functions in try await everyEntryPoint(path) {
            for (symbol, callee) in [("_foreign_value_self_made_then_parked", "Reading.doubled.getter"),
                                     ("_foreign_value_self_noted_then_parked", "Reading.scaled"),
                                     // x8 holds a frame address this body used itself.
                                     ("_foreign_value_self_scratch_then_parked", "Reading.doubled.getter")] {
                let function = try #require(functions.first { $0.symbol == symbol }, "\(path): \(symbol)")
                let site = try call(to: callee, in: function)
                #expect(site.callSelf == "?", Comment(rawValue: "\(path): \(symbol)\n" + function.renderPseudo()))
            }
        }
    }
}

/// A mutating member takes its receiver's address in x20; a non-mutating
/// member of the same one-word type takes the word in a register. With
/// both in reach of one write to x20, neither is proven to be the one that
/// takes it, and the second is not given a receiver because the first has
/// one: `Reading.scaled(self: ?, 3)` claimed an x20 receiver for a member
/// the machine passes none.
@Test func aMutatingMembersReceiverIsNotItsTypesIfPresent() async throws {
    for path in foreignValueSelfFixtures where FileManager.default.fileExists(atPath: path) {
        for functions in try await everyEntryPoint(path) {
            let function = try #require(
                functions.first { $0.symbol == "_foreign_value_self_bumped_then_scaled" }, "\(path)")
            let comment = Comment(rawValue: "\(path)\n" + function.renderPseudo())
            #expect(try call(to: "Reading.scaled", in: function).callSelf == nil, comment)
            let bump = try call(to: "Reading.bump", in: function).callSelf
            #expect(bump == "?" || bump?.hasPrefix("local_") == true, comment)
        }
    }
}

/// What the compiler emits: an `inout` address kept in x20 across a method
/// and a getter of a one-word struct, which takes `self` in a register
/// after its formals. Neither names a receiver.
@Test func aCompilerKeptAddressIsNoReceiverOfAnotherModulesValueMemberIfPresent() async throws {
    for path in foreignValueSelfFixtures where FileManager.default.fileExists(atPath: path) {
        for functions in try await everyEntryPoint(path) {
            // `tallyMade`: the register `self` would be in holds the call
            // before's result, and that call returns a Reading directly.
            // `tallyNoted`: it is written after a call that returns nothing.
            for (name, callee) in [("tally", "Reading.scaled"), ("tallyDoubled", "Reading.doubled.getter"),
                                   ("tallyMade", "Reading.doubled.getter"), ("tallyNoted", "Reading.scaled")] {
                let function = try #require(
                    functions.first { $0.displayName.hasPrefix("ForeignValueSelf.\(name)(") }, "\(path): \(name)")
                let site = try call(to: callee, in: function)
                #expect(site.callSelf == nil || site.callSelf == "?",
                        Comment(rawValue: "\(path): \(name)\n" + function.renderPseudo()))
            }
        }
    }
}

/// A receiver in x20 is named when the image proves the type's `self`
/// travels by address, each proof on its own body:
/// - `advance` (-O): the address is written to x20 and nothing but the one
///   call to `Reading.bump` can take it before it is replaced;
/// - `wideMade`: `Wide.make` returns a `Wide` through a result address, so
///   a `Wide` is passed indirectly, and the body reads x20 after the call;
/// - `wideNoted`: `kitNote()` returns nothing and nothing writes x0
///   before `total()`, so no `self` is in x0, and the body reads x20 after.
/// Where no proof holds (-Onone, and the outlined -Osize bodies) the
/// receiver is declined or absent, never a guess.
@Test func aReceiverProvenIndirectIsNamedIfPresent() async throws {
    let optimized = foreignValueSelfFixtures[1], size = foreignValueSelfFixtures[2]
    for path in foreignValueSelfFixtures where FileManager.default.fileExists(atPath: path) {
        for functions in try await everyEntryPoint(path) {
            for (name, callee, proven) in [
                ("advance", "Reading.bump", [optimized]), ("wideMade", "Wide.total", [optimized, size]),
                ("wideNoted", "Wide.total", [optimized, size]),
            ] {
                let function = try #require(
                    functions.first { $0.displayName.hasPrefix("ForeignValueSelf.\(name)(") }, "\(path): \(name)")
                let site = try call(to: callee, in: function)
                let comment = Comment(rawValue: "\(path): \(name)\n" + function.renderPseudo())
                if proven.contains(path) {
                    let receiver = try #require(site.callSelf, comment)
                    #expect(receiver == "arg0" || receiver.hasPrefix("local_"), comment)
                } else {
                    #expect(site.callSelf == nil || site.callSelf == "?", comment)
                }
            }
        }
    }
}

/// The controls, each a receiver x20 is proven to hold: a class instance
/// member of the same library, a resilient struct of a system library, and
/// a mutating member in this image whose body reads x20. Where the tip
/// names the receiver it stays named; where it names none, it is not
/// turned into a declined one.
@Test func aProvenX20ReceiverIsKeptIfPresent() async throws {
    for path in foreignValueSelfFixtures where FileManager.default.fileExists(atPath: path) {
        for functions in try await everyEntryPoint(path) {
            for (name, callee) in [("viaClass", "Gauge.scaled"), ("bridge", "URL._bridgeToObjectiveC"),
                                   ("advanceLocal", "Local.bump")] {
                let function = try #require(
                    functions.first { $0.displayName.hasPrefix("ForeignValueSelf.\(name)(") }, "\(path): \(name)")
                let site = try call(to: callee, in: function)
                let comment = Comment(rawValue: "\(path): \(name)\n" + function.renderPseudo())
                // Measured at the tip: `bridge` names no receiver at any
                // level (a `Foundation.URL` formal seeds nothing at entry),
                // and at -Osize `advanceLocal` moves the receiver into x20
                // inside an outlined function. Neither is declined as a
                // program library's value, which is what this pins there.
                let named = name != "bridge" && path != foreignValueSelfFixtures[0]
                    && !(name == "advanceLocal" && path.hasSuffix(".size.dylib"))
                if named {
                    #expect(site.callSelf == "arg0", comment)
                } else {
                    #expect(site.callSelf != "?", comment)
                }
            }
        }
    }
}

/// Only a library the system ships is known to be built with library
/// evolution. The standard library a program embeds is the system's.
@Test func onlyASystemLibraryIsKnownResilient() {
    func isSystem(_ library: String) -> Bool {
        Disassembler.ImportedFunctionReference(rawSymbol: "_$s1M1SV1fyS2iF", libraryName: library).isSystemLibrary
    }
    #expect(isSystem("/usr/lib/swift/libswiftCore.dylib"))
    #expect(isSystem("@rpath/libswiftCore.dylib"))
    #expect(isSystem("/System/Library/Frameworks/Foundation.framework/Versions/C/Foundation"))
    #expect(isSystem("/System/iOSSupport/System/Library/Frameworks/UIKit.framework/Versions/A/UIKit"))
    #expect(!isSystem("@rpath/libForeignValueSelfKit.dylib"))
    #expect(!isSystem("@loader_path/Frameworks/Kit.framework/Kit"))
    #expect(!isSystem("libForeignValueSelfKit.dylib"))
    #expect(!isSystem("/usr/local/lib/libKit.dylib"))
    #expect(!isSystem("/Library/Frameworks/Kit.framework/Versions/A/Kit"))
}
