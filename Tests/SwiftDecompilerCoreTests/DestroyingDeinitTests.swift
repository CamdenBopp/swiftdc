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
    // A subclass returns what its superclass's destructor hands back; that
    // call is inlined when optimized.
    let sub = try body("Sub.deinit")
    #expect(sub.last == (image == "libDestroyingDeinit.dylib" ? "return r0" : "return self"), "\(image): \(sub)")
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
