import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint F03-c. A class's destroying destructor (`M.C.deinit`) returns
/// the object it destroyed, for its caller to deallocate; the deallocating
/// one returns nothing. The name prints no signature, so the result was
/// rendered only where a caller in the image was seen to read it:
/// `Logged.deinit` ended in `return self` in a whole-image render and not
/// in a filtered one, and `Plain.deinit` in neither.
/// destroyingdeinit.swift states what each entry does.
private let images = ["libDestroyingDeinit.dylib", "libDestroyingDeinit.opt.dylib", "libDestroyingDeinit.size.dylib"]

private func statements(_ function: DisassembledFunction) -> [String] {
    function.renderStructured().components(separatedBy: "\n").dropFirst().dropLast()
        .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.hasPrefix("//") && !$0.isEmpty }
}

@Test(arguments: images)
func aDestroyingDeinitReturnsItsObjectIfPresent(image: String) async throws {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    func body(_ name: String) throws -> [String] {
        try statements(#require(functions.first { $0.displayName == "DestroyingDeinit.\(name)" }, "\(name) in \(image)"))
    }
    // The object itself, wherever the body leaves it in x0 by its own
    // instructions. -Osize outlines Box's whole body.
    var returningSelf = ["Plain", "Logged", "Reads", "Crate"]
    if image != "libDestroyingDeinit.size.dylib" { returningSelf.append("Box") }
    for type in returningSelf {
        #expect(try body("\(type).deinit").last == "return self", "\(image) \(type)")
    }
    // A subclass returns what its superclass's destructor hands back,
    // which is the object (sprint F03-e); that call is inlined when
    // optimized.
    let sub = try body("Sub.deinit")
    #expect(sub.last == "return self", "\(image): \(sub)")
    #expect(try body("Reads.deinit").first == "DestroyingDeinit.log(self.n)")
    // The deallocating entries, an Objective-C class's among them, and an
    // ordinary method return nothing.
    for name in ["Box", "Plain", "Logged", "Reads", "Sub", "Crate", "Bridged"].map({ "\($0).__deallocating_deinit" })
        + ["Plain.touch() -> ()"] {
        let text = try body(name)
        #expect(!text.contains { $0.hasPrefix("return") }, "\(image) \(name): \(text)")
    }
    #expect(!functions.contains { $0.displayName == "DestroyingDeinit.Bridged.deinit" })
}

/// The result is the entry's own, not something a caller has to show: a
/// function rendered alone says the same.
@Test(arguments: images)
func aFilteredDestroyingDeinitRendersAsInTheWholeImageIfPresent(image: String) async throws {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let whole = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    for type in ["Plain", "Logged", "Reads", "Sub", "Crate"] {
        let name = "DestroyingDeinit.\(type).deinit"
        let alone = try await withStableDependencies {
            try await Disassembler(preset: .default).disassemble(path: path, functionFilter: name)
        }
        let filtered = try #require(alone.first { $0.displayName == name }, "\(name) in \(image)")
        let unfiltered = try #require(whole.first { $0.displayName == name })
        #expect(statements(filtered) == statements(unfiltered), "\(image) \(name)")
        #expect(statements(filtered).last?.hasPrefix("return ") == true, "\(image) \(name)")
    }
}

@Test func onlyABareDeinitNameIsADestroyingDestructor() {
    #expect(DisassembledFunction.isDestroyingDeinit("M.C.deinit"))
    #expect(DisassembledFunction.isDestroyingDeinit("M.Outer.Inner.deinit"))
    #expect(DisassembledFunction.isDestroyingDeinit("M.Duo<A, B>.deinit"))
    // The other destructor entries.
    #expect(!DisassembledFunction.isDestroyingDeinit("M.C.__deallocating_deinit"))
    #expect(!DisassembledFunction.isDestroyingDeinit("M.C.__isolated_deallocating_deinit"))
    // Some other function with the destructor's name in its own.
    #expect(!DisassembledFunction.isDestroyingDeinit("merged M.C.deinit"))
    #expect(!DisassembledFunction.isDestroyingDeinit("@objc M.C.deinit"))
    #expect(!DisassembledFunction.isDestroyingDeinit("generic specialization <Swift.Int> of M.C.deinit"))
    // A method spelled `deinit` prints its signature.
    #expect(!DisassembledFunction.isDestroyingDeinit("M.C.deinit() -> ()"))
    #expect(!DisassembledFunction.isDestroyingDeinit("M.C.deinit(Swift.Int) -> M.C.deinit"))
    #expect(!DisassembledFunction.isDestroyingDeinit("deinit"))

    #expect(Disassembler.destroyingDeinitResult(symbol: "_$s16DestroyingDeinit6LoggedCfd", displayName: "DestroyingDeinit.Logged.deinit") == .integer)
    #expect(Disassembler.destroyingDeinitResult(symbol: "_$s16DestroyingDeinit6LoggedCfD", displayName: "DestroyingDeinit.Logged.__deallocating_deinit") == nil)
    // A C symbol that only looks like one.
    #expect(Disassembler.destroyingDeinitResult(symbol: "_module.C.deinit", displayName: "module.C.deinit") == nil)
}

/// Sprint F03-e. A call to a destroying destructor returns the object the
/// caller passed in x20. Taken as an opaque result, a subclass's
/// destructor returned `r0` and released `[r0 + 32]`, and a deallocating
/// entry freed `Logged.deinit(…)`.
@Test func aCallToADestroyingDeinitReturnsItsReceiverIfPresent() async throws {
    // -Onone keeps the calls; optimized, they are inlined.
    let path = "Fixtures/Sample/libDestroyingDeinit.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    func function(_ name: String) throws -> DisassembledFunction {
        try #require(functions.first { $0.displayName == "DestroyingDeinit.\(name)" }, "\(name)")
    }
    let sub = try function("Sub.deinit")
    #expect(statements(sub) == ["DestroyingDeinit.log(9)", "DestroyingDeinit.Logged.deinit(…)", "return self"])
    // Its own field, released after the superclass's destructor returns.
    #expect(sub.render().contains("swift_release  args(self.extra)"), Comment(rawValue: sub.render()))
    for (type, size) in [("Box", 24), ("Plain", 32), ("Logged", 32), ("Reads", 32), ("Sub", 40)] {
        let text = try statements(function("\(type).__deallocating_deinit"))
        #expect(text.count == 2 && text[0].hasPrefix("DestroyingDeinit.\(type).deinit("), "\(type): \(text)")
        #expect(text.last == "swift_deallocClassInstance(self, \(size), 7)", "\(type): \(text)")
    }
}

/// `bl callee; ret`, with x20 holding `self` or nothing known.
@Test func onlyADestroyingDeinitHandsItsReceiverBack() throws {
    let words: [UInt32] = [0x94000000, 0xd65f03c0]
    let bytes = Data(words.flatMap { word in (0 ..< 4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let engine = try #require(CapstoneEngine())
    func exit(callee: String, entry: MethodEntryConvention?) -> AbstractValue? {
        let instructions = engine.disassemble(bytes, address: 0x1000).map {
            Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                        branchTarget: $0.branchTarget, detail: $0.detail,
                        callee: .kept($0.controlFlow == .call ? callee : nil))
        }
        let function = DisassembledFunction(symbol: "caller", demangledName: nil, startAddress: 0x1000,
                                            instructions: instructions, source: .address)
        return ValueTracer().analyze(function, entry: entry).exitValues[0x1004]
    }
    let method = MethodEntryConvention.swiftInstance(scalarArguments: [:])
    #expect(exit(callee: "M.C.deinit", entry: method) == .selfPointer)
    // The deallocating entry returns nothing, and a method its own result.
    #expect(exit(callee: "M.C.__deallocating_deinit", entry: method) != .selfPointer)
    #expect(exit(callee: "M.C.next() -> M.C", entry: method) != .selfPointer)
    // x20 unknown: the result is still the call's, not nothing.
    let opaque = exit(callee: "M.C.deinit", entry: nil)
    #expect(opaque == exit(callee: "M.C.next() -> M.C", entry: nil))
    #expect(opaque != nil && opaque != .unknown && opaque != .selfPointer)
}
