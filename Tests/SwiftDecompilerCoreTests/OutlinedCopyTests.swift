import Foundation
import Testing
import Demangling
@testable import SwiftDecompilerCore

/// outlinedcopy.swift. IRGen's `outlined init with copy of T` takes
/// (source, destination) and returns the destination. Between a field of
/// self and the result, both of the helper's type, it is the assignment:
/// `outlined init with copy of P(&self.e, &result, …)` reads
/// `result = self.e`. `&self.w` is also the address of w's first member,
/// which a helper for P copies alone, and a result of another type holds
/// the copy in a member: both stay calls.
@Test(arguments: ["Onone", "O", "Osize"])
func anOutlinedCopyBetweenStorageOfItsTypeIsAnAssignmentIfPresent(level: String) async throws {
    let path = "Fixtures/Sample/libOutlinedCopy.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func body(_ name: String) throws -> String {
        try #require(functions.first { $0.displayName.hasPrefix("OutlinedCopy.Box.\(name)(") }, "no \(name)").renderStructured()
    }
    if level == "Onone" {
        let getE = try body("getE")
        #expect(getE.contains("result = self.e") && !getE.contains("outlined init"), Comment(rawValue: getE))
    }
    let firstE = try body("firstE")
    #expect(firstE.contains("outlined init with copy of OutlinedCopy.P(&self.w, &result") && !firstE.contains("result = "),
            Comment(rawValue: firstE))
    let rebuilt = try body("rebuilt")
    #expect(rebuilt.contains("outlined init with copy of OutlinedCopy.P(&self.e,") && !rebuilt.contains("result = "),
            Comment(rawValue: rebuilt))
}

@Test func onlyTheFourCopyHelpersAreOutlinedCopies() {
    func op(_ symbol: String) -> DisassembledFunction.OutlinedCopyOperation? {
        guard let name = (try? demangleAsNode(symbol))?.print(using: .default) else { return nil }
        return DisassembledFunction.outlinedCopyOperation(symbol: symbol, printedName: name)
    }
    #expect(op("$s12OutlinedCopy1P_pWOc") == .init(isTake: false, isAssign: false, type: "OutlinedCopy.P"))
    #expect(op("$s12OutlinedCopy1P_pWOb") == .init(isTake: true, isAssign: false, type: "OutlinedCopy.P"))
    // An outlined destroy is not a copy.
    #expect(op("$s12OutlinedCopy1P_pWOh") == nil)
    // A C function printed like one is not one.
    #expect(DisassembledFunction.outlinedCopyOperation(symbol: "_fake", printedName: "outlined init with copy of M.T") == nil)
}
