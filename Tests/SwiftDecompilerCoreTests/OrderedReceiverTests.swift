import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint F01-b. A struct receiver passed directly arrives as the registers
/// its scalars lower to, after the formal parameters. Only two shapes were
/// placed (word integers, and scalars each alone in an 8-byte unit), so
/// `{ a: Int16, b: Float16, c: Int16 }`, which is w1, h0, w2 after
/// `(x: Int)`, fell back to an x20 receiver the method never reads and
/// rendered `return ?`. orderedreceiver.swift states the true behaviour.
private let unoptimized = "libOrderedReceiver.dylib"
private let images = [unoptimized, "libOrderedReceiver.opt.dylib", "libOrderedReceiver.size.dylib"]

private func functions(in image: String) async throws -> [DisassembledFunction]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    return try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
}

private func body(_ name: String, in functions: [DisassembledFunction]) throws -> String {
    let function = try #require(functions.first { $0.displayName.hasPrefix("OrderedReceiver.\(name)(") }, "\(name)")
    return function.renderStructured().components(separatedBy: "\n").dropFirst().dropLast()
        .map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
}

private let a = "(((self.a & 0xffffffff) << 48) >>ˢ 48)"
private let c = "(((self.c & 0xffffffff) << 48) >>ˢ 48)"

/// The float keeps the two integers apart: a is the first integer register
/// after x, c the second, and b the first float register.
@Test(arguments: images)
func aSplitReceiverIsItsOrderedRegistersIfPresent(image: String) async throws {
    guard let functions = try await functions(in: image) else { return }
    let sum = try body("Split.sum", in: functions)
    #expect(sum == (image == unoptimized ? "return ((\(a) + \(c)) + arg0)" : "return ((arg0 + \(a)) + \(c))"))
    let entry = try #require(functions.first { $0.displayName.hasPrefix("OrderedReceiver.Split.sum(") })
    // Not the address-in-x20 form the fallback seeded.
    #expect(!entry.renderStructured().contains("self: "))
}

/// A float formal advances only the float bank: `after(x, y)` still has a
/// in the second integer register and c in the third, and subtracts a.
@Test func aFloatFormalMovesOnlyTheFloatBankIfPresent() async throws {
    guard let plain = try await functions(in: unoptimized) else { return }
    #expect(try body("Split.after", in: plain) == "return ((\(c) - \(a)) + arg0)")
    #expect(try body("Split.scaled", in: plain) == "return (self.b + Float16(arg0))")
    guard let size = try await functions(in: "libOrderedReceiver.size.dylib") else { return }
    #expect(try body("Split.after", in: size) == "return ((arg0 - \(a)) + \(c))")
}

/// A register that is not one scalar field names nothing: two integers
/// merged into one register. The float after
/// them is still placed. Five registers go by address, as before.
@Test(arguments: images)
func aRegisterThatIsNotOneFieldNamesNothingIfPresent(image: String) async throws {
    guard let functions = try await functions(in: image) else { return }
    #expect(try body("Merged.sum", in: functions) == "return ?")
    // The merged register still takes its place: d is the one after it.
    let last = try body("Tail.last", in: functions)
    #expect(last == "return (self.d + arg0)", "\(last)")
    let five = try body("Five.sum", in: functions)
    #expect(five.contains("self.a") && five.contains("self.c") && five.contains("self.e"), "\(five)")
    guard image == unoptimized else { return }
    #expect(try body("Merged.scaled", in: functions) == "return (self.b + Float16(arg0))")
    // A nested struct that is one scalar is that scalar's register, named
    // by the wrapper field (sprint L03-b): Int(inner.v) + Int(c) + x.
    #expect(try body("Nested.sum", in: functions)
        == "return (((((self.inner & 0xffffffff) << 48) >>ˢ 48) + (((self.c & 0xffffffff) << 48) >>ˢ 48)) + arg0)")
    // A mutating receiver is its address: the writes stay field writes.
    let bump = try body("Split.bump", in: functions)
    #expect(bump.hasPrefix("self.a = (arg0 & 0xffff)\nself.c = "), "\(bump)")
}

/// The name does not say `mutating`. A mutating method that only passes
/// its address on reads none of the receiver's registers, and keeps the
/// address: `poke(self, arg0)`. A class method keeps its reference.
@Test(arguments: images)
func aReceiverNothingReadsAtEntryStaysAnAddressIfPresent(image: String) async throws {
    guard let functions = try await functions(in: image) else { return }
    #expect(try body("Split.relay", in: functions) == "OrderedReceiver.poke(self, arg0)")
    let held = try body("Held.sum", in: functions)
    #expect(held.contains("(self.n << 48)") && held.contains("(self.m << 48)"), "\(held)")
    guard image == unoptimized else { return }
    // A generic struct's method: its metadata is among the registers.
    #expect(try body("Box.sum", in: functions) == "return ?")
    let relay = try #require(functions.first { $0.displayName.hasPrefix("OrderedReceiver.Split.relay(") })
    let sum = try #require(functions.first { $0.displayName.hasPrefix("OrderedReceiver.Split.sum(") })
    #expect(!Disassembler.readsAtEntry(["x1", "x2", "v0"], in: relay))
    #expect(Disassembler.readsAtEntry(["x1", "x2", "v0"], in: sum))
    // x0, the formal, is read by both: only the receiver's registers count.
    #expect(Disassembler.readsAtEntry(["x0"], in: relay))
}

/// A class-typed field is one register, so the Bool after it is the third
/// receiver register, not the second: `pick` is `f ? p : x`. Read without
/// the image's class index, the reference took no register and f was
/// named in its place (`PtrRef.r.getter` returned `self.f`).
@Test func aClassReferenceFieldTakesItsRegisterIfPresent() async throws {
    guard let plain = try await functions(in: unoptimized) else { return }
    #expect(try body("Linked.pick", in: plain) == "return (((self.f & 1) == 0) ? arg0 : self.p)")
    guard let size = try await functions(in: "libOrderedReceiver.size.dylib") else { return }
    #expect(try body("Linked.pick", in: size) == "return (((self.f & 1) != 0) ? self.p : arg0)")
    #expect(try body("Linked.held", in: size).hasSuffix("return self.r"))
}

/// The placement itself: each register in order with the field it is.
@Test func aReceiverRegisterIsAFieldOnlyWhenItHoldsExactlyOneIfPresent() async throws {
    let path = "Fixtures/Sample/\(unoptimized)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let machO = try BinaryLoader.load(path: path)
    let maps = try await withStableDependencies { try FieldMapBuilder.build(in: machO) }
    let classes = ClassTypeIndex.build(in: machO)
    func registers(_ type: String) throws -> [String]? {
        let map = try #require(maps["OrderedReceiver.\(type)"], "\(type)")
        return SwiftLowering.directReceiverRegisters(
            of: map, fieldMaps: maps, enumCaseIndex: EnumCaseIndex(), classTypeIndex: classes)?.map {
            "\($0.isFloat ? "v" : "x"):\($0.offset.map(String.init) ?? "-")"
        }
    }
    #expect(try registers("Split") == ["x:0", "v:2", "x:4"])
    // a and c in one register, which is neither.
    #expect(try registers("Merged") == ["x:-", "v:4"])
    #expect(try registers("Tail") == ["x:-", "v:4", "x:8"])
    // `inner` is a struct that is one Int16 at the same bytes: a field.
    #expect(try registers("Nested") == ["x:0", "v:2", "x:4"])
    // A class reference is a register of its own, between p and f.
    #expect(try registers("Linked") == ["x:0", "x:8", "x:16"])
    // A generic struct and a class are never placed this way.
    #expect(try registers("Box") == nil)
    #expect(try registers("Held") == nil)
    // Five registers: by address.
    #expect(try registers("Five") == nil)
}

/// The entry scan proves nothing past a call: the callee may have written
/// the register, so a read after it is not a read of the incoming value.
@Test func theEntryScanStopsAtACall() throws {
    let engine = try #require(CapstoneEngine())
    func function(_ words: [UInt32]) -> DisassembledFunction {
        let bytes = words.flatMap { word in (0..<4).map { UInt8((word >> ($0 * 8)) & 0xff) } }
        let instructions = engine.disassemble(Data(bytes), address: 0).map {
            Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                        branchTarget: $0.branchTarget, detail: $0.detail)
        }
        return DisassembledFunction(symbol: "_t", demangledName: "t", startAddress: 0,
                                    instructions: instructions, source: .symbol)
    }
    // bl +16; add x0, x0, x1; ret
    #expect(!Disassembler.readsAtEntry(["x1"], in: function([0x9400_0004, 0x8b01_0000, 0xd65f_03c0])))
    // add x0, x0, x1; ret
    #expect(Disassembler.readsAtEntry(["x1"], in: function([0x8b01_0000, 0xd65f_03c0])))
    // mov x1, x0; add x0, x0, x1; ret: written first.
    #expect(!Disassembler.readsAtEntry(["x1"], in: function([0xaa00_03e1, 0x8b01_0000, 0xd65f_03c0])))
    // ldr x0, [x1]; ret: a base register is a read.
    #expect(Disassembler.readsAtEntry(["x1"], in: function([0xf940_0020, 0xd65f_03c0])))
}
