import Foundation
import Testing
@testable import SwiftDecompilerCore

private let thinSelfImage = "Fixtures/Sample/libThinSelf.O.dylib"

private func thinSelfBodies() async throws -> ((String) throws -> String)? {
    guard FileManager.default.fileExists(atPath: thinSelfImage) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: thinSelfImage) }
    return { name in
        try #require(functions.first { $0.displayName == name }, "no \(name)").renderStructured()
    }
}

/// thinself.swift at -O. A clone that re-owned a class method's `self` is
/// thin: `self` is the general register after the formals, not x20. Each
/// body is its source: `weight &* 7 &+ n`, `weight &+ 19`, `a &- b &+
/// weight`, `level &* 13 &+ n`.
@Test func aThinCloneReadsItsSelfAfterTheFormalsIfPresent() async throws {
    guard let body = try await thinSelfBodies() else { return }
    let owned = "function signature specialization <Arg[1] = Owned To Guaranteed> of ThinSelf."
    let scaled = try body(owned + "Node.scaled(Swift.Int) -> Swift.Int")
    #expect(scaled.contains("return ((arg0 - self.weight) + (self.weight << 3))"), Comment(rawValue: scaled))
    let total = try body(
        "function signature specialization <Arg[0] = Owned To Guaranteed> of ThinSelf.Node.total() -> Swift.Int")
    #expect(total.contains("return (self.weight + 19)"), Comment(rawValue: total))
    let two = try body(
        "function signature specialization <Arg[2] = Owned To Guaranteed> of ThinSelf.Node.two(Swift.Int, Swift.Int) -> Swift.Int")
    #expect(two.contains("return ((arg0 - arg1) + self.weight)"), Comment(rawValue: two))
    let open = try body(owned + "Open.open(Swift.Int) -> Swift.Int")
    #expect(open.contains("return (arg0 + (self.level * 13))"), Comment(rawValue: open))
}

/// The controls. A `Dead` self is gone, an `Exploded` one is its fields, a
/// struct's thin self is its field's value and a throwing clone's `Arg[n]`
/// do not count the formals alone: none names a `self`. A Double formal
/// leaves self in x0, where the float result's conversion is not followed,
/// and the unmodified method still reads x20.
@Test func aCloneWhoseSelfIsNotOneRetainedObjectNamesNoSelfIfPresent() async throws {
    guard let body = try await thinSelfBodies() else { return }
    let prefix = "function signature specialization <Arg[1] = "
    let dead = try body(prefix + "Dead> of ThinSelf.Node.ignoresSelf(Swift.Int) -> Swift.Int")
    #expect(dead.contains("return (arg0 * 41)") && !dead.contains("self"), Comment(rawValue: dead))
    for name in ["Owned To Guaranteed> of ThinSelf.Wrap.eaten(Swift.Int) -> Swift.Int",
                 "Exploded> of ThinSelf.Pair2.onlyB(Swift.Int) -> Swift.Int",
                 "Owned To Guaranteed> of ThinSelf.Node.checked(Swift.Int) throws -> Swift.Int"] {
        let text = try body(prefix + name)
        #expect(text.contains("return ?") && !text.contains("self"), Comment(rawValue: text))
    }
    let plain = try body("ThinSelf.Node.plain(Swift.Int) -> Swift.Int")
    #expect(plain.contains("return ((arg0 + self.weight) - 3)"), Comment(rawValue: plain))
}

/// The proof on its own, one link missing at a time.
@Test func aThinSelfNeedsEveryLinkOfItsProof() {
    let classes = ClassTypeIndex(classNames: ["Node"], qualifiedClassNames: ["M.Node"])
    func entry(_ clause: String, _ original: String, _ scalars: [String: Int]?, reads: [Int])
        -> [String: AbstractValue]? {
        let function = DisassembledFunction(
            symbol: "_$s1M4NodeC6scaledyS2iFTf4nd_n",
            demangledName: "function signature specialization <\(clause)> of \(original)",
            startAddress: 0x1000, instructions: [], source: .symbol)
        let result = Disassembler.thinRetainedSelfEntry(
            scalars.map { .swiftFunction(scalarArguments: $0) }, of: function, classTypeIndex: classes,
            provenArgumentReads: RegisterSet(reads))
        guard case .swiftValueInstance(let seeds)? = result?.entry else { return nil }
        return seeds
    }
    let owned = "Owned To Guaranteed"
    let scaled = "M.Node.scaled(Swift.Int) -> Swift.Int"
    #expect(entry("Arg[1] = \(owned)", scaled, ["x0": 0], reads: [0, 1]) == ["x0": .argument(0), "x1": .selfPointer])
    // A Double formal takes no general register: self is x0, not x1.
    #expect(entry("Arg[1] = \(owned)", "M.Node.mixed(Swift.Double) -> Swift.Int", ["v0": 0], reads: [0, 1])
        == ["v0": .argument(0), "x0": .selfPointer])
    // A Dead formal moves every register after it.
    #expect(entry("Arg[0] = Dead, Arg[1] = \(owned)", scaled, ["x0": 0], reads: [0, 1]) == nil)
    // An Exploded self is its fields.
    #expect(entry("Arg[1] = Exploded", scaled, ["x0": 0], reads: [0, 1]) == nil)
    // Only a formal re-owned: self is untouched and the clone is still a method.
    #expect(entry("Arg[0] = \(owned)", "M.Node.take(M.Node) -> Swift.Int", ["x0": 0], reads: [0, 1]) == nil)
    // A change past self is no argument of this signature.
    #expect(entry("Arg[1] = \(owned), Arg[2] = \(owned)", scaled, ["x0": 0], reads: [0, 1]) == nil)
    // A clone of a clone has its inner clone's registers.
    #expect(entry("Arg[1] = \(owned)", "generic specialization <Swift.Int> of \(scaled)", ["x0": 0], reads: [0, 1]) == nil)
    #expect(entry("Arg[1] = \(owned)", "function signature specialization <Arg[0] = Dead> of \(scaled)",
                  ["x0": 0], reads: [0, 1]) == nil)
    // The body never reads the register self would be in.
    #expect(entry("Arg[1] = \(owned)", scaled, ["x0": 0], reads: [0]) == nil)
    // One of two formals placed: the registers the formals take are unknown.
    #expect(entry("Arg[2] = \(owned)", "M.Node.two(Swift.Int, Swift.Int) -> Swift.Int", ["x0": 0], reads: [0, 1, 2]) == nil)
    #expect(entry("Arg[2] = \(owned)", "M.Node.two(Swift.Int, Swift.Int) -> Swift.Int", ["x0": 0, "x1": 1], reads: [0, 1, 2])
        == ["x0": .argument(0), "x1": .argument(1), "x2": .selfPointer])
}
