import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Where a member takes `self` is not something a caller's listing says.
/// `receiver-native-oracle` (receivernative.c) finds out by running each
/// member of receiverkit.swift under four hypotheses, each in a child
/// process: `self` by value in the registers after the formals, by address
/// in x20, as a reference in x20, or nowhere. These tests hold swiftdc's
/// render of each call in receiveruse.swift to what the machine did.
private enum Convention: String {
    case value, address, reference, none
}

private let fixtures = "Fixtures/Sample"
private let levels = ["", ".opt", ".size"]
private let members = ["One.sum", "One.twice", "One.bump", "One.fixed", "FrozenOne.sum", "Two.sum", "Four.sum",
                       "Five.sum", "Five.fixed", "Holder.sum", "Opaque.sum", "Empty.sum", "Flag.sum", "Counter.sum"]

/// Each member's convention by `<kit image> <member>`, or nil when the
/// oracle is not built. A member with no single answer fails here.
private func conventions() throws -> [String: Convention]? {
    let oracle = "\(fixtures)/receiver-native-oracle"
    guard FileManager.default.fileExists(atPath: oracle) else { return nil }
    let process = Process(), pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: oracle)
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    try process.run()
    let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    process.waitUntilExit()
    try #require(process.terminationStatus == 0, Comment(rawValue: output))
    var result: [String: Convention] = [:]
    for line in output.split(separator: "\n") where line.hasPrefix("OBS ") {
        let parts = line.split(separator: " ").map(String.init)
        try #require(parts.count == 8 && parts[3] == "returned", Comment(rawValue: String(line)))
        var held: Set<Convention> = []
        for pair in parts.dropFirst(4) {
            let sides = pair.split(separator: "=").map(String.init)
            let convention = try #require(sides.count == 2 ? Convention(rawValue: sides[0]) : nil,
                                          Comment(rawValue: String(line)))
            if sides[1] == "1" { held.insert(convention) }
        }
        // No `self` at all satisfies every hypothesis that can be posed.
        let answer: Convention = held.contains(.none) ? .none : try #require(
            held.count == 1 ? held.first : nil, Comment(rawValue: "no single convention: \(line)"))
        result["\(parts[1]) \(parts[2])"] = answer
    }
    try #require(output.split(separator: "\n").last == "PASS receiver native: \(result.count) observations",
                 Comment(rawValue: output))
    return result
}

/// The call to `member` in its caller, in `image`.
private func callSite(to member: String, in image: String) async throws -> (Instruction, String)? {
    let path = "\(fixtures)/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let name = "use" + member.split(separator: ".").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined()
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: name + "(")
    }
    let function = try #require(functions.first { $0.displayName.contains(".\(name)(") }, "\(image): \(name)")
    let site = try #require(
        function.instructions.first { DisassembledFunction.calleeName(of: $0)?.contains(".\(member)") == true },
        Comment(rawValue: "\(image): \(member)\n" + function.renderPseudo()))
    return (site, function.renderPseudo())
}

@Test func theOracleFindsOneConventionForEveryMemberIfPresent() throws {
    guard let conventions = try conventions() else { return }
    #expect(conventions.count == 2 * members.count)
    // What the convention says, as the machine confirmed it. A struct of up
    // to four words travels by value; five, or one with no fixed copy, by
    // address; a mutating member always by address; a class by reference.
    let plain: [String: Convention] = [
        "One.sum": .value, "One.twice": .value, "One.bump": .address, "One.fixed": .none,
        "FrozenOne.sum": .value, "Two.sum": .value, "Four.sum": .value, "Five.sum": .address, "Five.fixed": .none,
        "Holder.sum": .value, "Opaque.sum": .address, "Empty.sum": .none, "Flag.sum": .value,
        "Counter.sum": .reference,
    ]
    // Built with library evolution, everything not frozen goes by address.
    var resilient = plain.mapValues { $0 == .value ? Convention.address : $0 }
    resilient["FrozenOne.sum"] = .value
    for member in members {
        #expect(conventions["libReceiverKit.dylib \(member)"] == plain[member], "\(member)")
        #expect(conventions["libReceiverKitResilient.dylib \(member)"] == resilient[member], "resilient \(member)")
    }
}

/// Soundness, against the machine. Where `self` is not in x20, no value is
/// named a receiver. Where it is, a named receiver is the caller's third
/// parameter or a copy of it, never one of the two `inout` addresses the
/// caller keeps in callee-saved registers.
@Test func noCallNamesAReceiverTheMachineDidNotPassIfPresent() async throws {
    guard let conventions = try conventions() else { return }
    for (kit, use) in [("libReceiverKit.dylib", "libReceiverUse"),
                       ("libReceiverKitResilient.dylib", "libReceiverUseResilient")] {
        for level in levels {
            for member in members {
                let convention = try #require(conventions["\(kit) \(member)"])
                guard let (site, text) = try await callSite(to: member, in: "\(use)\(level).dylib") else { continue }
                let comment = Comment(rawValue: "\(use)\(level) \(member): \(convention)\n\(text)")
                switch convention {
                case .none where member.hasSuffix(".fixed"):
                    // A static takes nothing: not even an unknown receiver.
                    #expect(site.callSelf == nil, comment)
                case .value, .none:
                    #expect(site.callSelf == nil || site.callSelf == "?", comment)
                case .address, .reference:
                    if let receiver = site.callSelf, receiver != "?" {
                        #expect(receiver == "arg2" || receiver.hasPrefix("local_"), comment)
                    }
                    // A parameter of a type its library shows passed by
                    // address is the receiver itself, where the caller
                    // moves x2 to x20 and calls: no copy, no other name.
                    if ["Five.sum", "Opaque.sum"].contains(member), level != ".size" {
                        #expect(site.callSelf == "arg2", comment)
                    }
                }
            }
        }
    }
}

/// Completeness, as it stands: which receivers the machine passed in x20
/// are named, which are declined as `self: ?`, and which print no receiver
/// at all. A change here is a change in what is recovered; the last group
/// is the open work.
@Test func theReceiversRecoveredAreTheOnesRecordedIfPresent() async throws {
    guard let conventions = try conventions() else { return }
    var named: Set<String> = [], declined: Set<String> = [], absent: Set<String> = []
    for (kit, use) in [("libReceiverKit.dylib", "libReceiverUse"),
                       ("libReceiverKitResilient.dylib", "libReceiverUseResilient")] {
        for level in levels {
            for member in members {
                let convention = try #require(conventions["\(kit) \(member)"])
                guard convention == .address || convention == .reference,
                      let (site, _) = try await callSite(to: member, in: "\(use)\(level).dylib") else { continue }
                let key = "\(use)\(level) \(member)"
                switch site.callSelf {
                case nil: absent.insert(key)
                case "?"?: declined.insert(key)
                default: named.insert(key)
                }
            }
        }
    }
    guard !named.isEmpty || !declined.isEmpty || !absent.isEmpty else { return }
    let expectedNamed: Set<String> = [
        "libReceiverUse Counter.sum", "libReceiverUse.opt Counter.sum", "libReceiverUse.size Counter.sum",
        "libReceiverUseResilient Counter.sum", "libReceiverUseResilient.opt Counter.sum",
        "libReceiverUseResilient.size Counter.sum",
        "libReceiverUse.opt One.bump", "libReceiverUseResilient.opt One.bump",
        // The library that defines Five and Opaque shows them too large or
        // address-only, so the caller's third parameter is one address
        // (`ProviderEvidence`). x20 at each of these calls was observed
        // under a debugger to be that address.
        "libReceiverUse Five.sum", "libReceiverUse Opaque.sum",
        "libReceiverUse.opt Five.sum", "libReceiverUse.opt Opaque.sum",
        "libReceiverUseResilient Five.sum", "libReceiverUseResilient Opaque.sum",
        "libReceiverUseResilient.opt Five.sum", "libReceiverUseResilient.opt Opaque.sum",
    ]
    // At -O every by-address member whose caller proves its type passed by
    // address says so, the receiver's value unknown.
    let expectedDeclined: Set<String> = [
        "libReceiverUse One.bump", "libReceiverUseResilient One.bump",
        "libReceiverUseResilient.opt One.sum", "libReceiverUseResilient.opt One.twice",
        "libReceiverUseResilient.opt Two.sum", "libReceiverUseResilient.opt Four.sum",
        "libReceiverUseResilient.opt Holder.sum", "libReceiverUseResilient.opt Flag.sum",
        "libReceiverUseResilient.size One.twice",
        // At -Osize an outlined function sets x20: the member is known to
        // take a receiver, and its value is not followed.
        "libReceiverUse.size Five.sum", "libReceiverUse.size Opaque.sum",
        "libReceiverUseResilient.size Five.sum", "libReceiverUseResilient.size Opaque.sum",
    ]
    #expect(named == expectedNamed, Comment(rawValue: "named: \(named.sorted())"))
    #expect(declined == expectedDeclined, Comment(rawValue: "declined: \(declined.sorted())"))
    // Of the 42 calls whose receiver the machine passed in x20: 16 named,
    // 13 declined, and 13 that print no receiver, all at -Onone and
    // -Osize, where the caller copies the value or sets x20 in an outlined
    // function and no proof here reaches it.
    #expect(named.count + declined.count + absent.count == 42)
    #expect(absent.count == 13, Comment(rawValue: "absent: \(absent.count) \(absent.sorted())"))
}

/// A parameter of no proven footprint places nothing after it, but those
/// before it are where the convention put them: `useFiveSum(inout Int,
/// inout Int, Five)` has its two addresses in x0 and x1 whatever a `Five`
/// is. The entry seeded nothing, and the body's stores through them read
/// `mem64[x21] = x8`. A list that must be whole, as a call's layout must,
/// is still none.
@Test(arguments: ["libReceiverUse.opt.dylib", "libReceiverUseResilient.opt.dylib"])
func theParametersBeforeAnUnprovenOneAreSeededIfPresent(image: String) async throws {
    let path = "\(fixtures)/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "useFiveSum(")
    }
    let function = try #require(functions.first { $0.displayName.contains(".useFiveSum(") })
    for text in [function.renderStructured(), function.renderPseudo()] {
        #expect(text.contains("mem64[arg0] = "), Comment(rawValue: text))
        #expect(text.contains("mem64[arg1] = "), Comment(rawValue: text))
        #expect(!text.contains("mem64[x21]"), Comment(rawValue: text))
        // The third parameter is placed by what its library shows: the
        // address of a Five, which is the receiver.
        #expect(text.contains("Five.sum(self: arg2, 3)"), Comment(rawValue: text))
    }
    // From the client's own image alone, the third parameter is not placed.
    #expect(Disassembler.swiftArgumentRegisters(of: function) == nil)
    let prefix = try #require(Disassembler.swiftArgumentRegisters(of: function, keepingProvenPrefix: true))
    #expect(prefix.scalars == ["x0": 0, "x1": 1])
}
