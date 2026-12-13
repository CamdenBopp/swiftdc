import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A completion handler's block implementation is entered by the C block
/// convention: the block in x0, then the block's formals. objcasyncflag.h
/// declares two handlers whose success flag has opposite senses, one with
/// a floating-point result and one with a struct result.

private let thunkPrefix = "@objc completion handler block implementation for "
private func thunk(_ formals: String, result: String, suffix: String = "") -> String {
    thunkPrefix + "@escaping @callee_unowned @convention(block) @Sendable (" + formals + ") -> () with result type "
        + result + suffix
}

@Test func aCompletionBlocksFormalsFollowTheBlock() {
    let flagged = thunk("@unowned Swift.Bool, @unowned Swift.Int, @unowned Swift.Optional<__C.NSError>",
                        result: "Swift.Int", suffix: " zero on error")
    #expect(AsyncFuncletIndex.completionBlockRegisters(ofThunk: flagged) == ["x0": 0, "x1": 1, "x2": 2, "x3": 3])
    #expect(AsyncFuncletIndex.completionBlockRegisters(ofThunk: thunk("@unowned Swift.Int", result: "Swift.Int"))
        == ["x0": 0, "x1": 1])
    // No formal: the block alone.
    #expect(AsyncFuncletIndex.completionBlockRegisters(ofThunk: thunk("", result: "()")) == ["x0": 0])
    // Not marked @Sendable.
    #expect(AsyncFuncletIndex.completionBlockRegisters(
        ofThunk: thunkPrefix + "@escaping @callee_unowned @convention(block) (@unowned Swift.Int) -> () with result type Swift.Int")
        == ["x0": 0, "x1": 1])
}

@Test func aFormalThatIsNotOneGeneralRegisterDeclinesTheEntry() {
    let error = "@unowned Swift.Optional<__C.NSError>"
    // d0, which leaves the error in x1.
    #expect(AsyncFuncletIndex.completionBlockRegisters(ofThunk: thunk("@unowned Swift.Double, \(error)", result: "Swift.Double")) == nil)
    // Two registers, or by address.
    #expect(AsyncFuncletIndex.completionBlockRegisters(ofThunk: thunk("@unowned __C._NSRange, \(error)", result: "__C._NSRange")) == nil)
    // An imported type that is not optional may be a struct.
    #expect(AsyncFuncletIndex.completionBlockRegisters(ofThunk: thunk("@unowned __C.NSString", result: "Swift.String")) == nil)
    #expect(AsyncFuncletIndex.completionBlockRegisters(ofThunk: thunk("@unowned Swift.Optional<Swift.Double>", result: "Swift.Double")) == nil)
    #expect(AsyncFuncletIndex.completionBlockRegisters(ofThunk: thunk("@unowned Swift.Optional<__C.NSArray<__C.NSString>>", result: "Swift.Int")) == nil)
    // Another ownership convention.
    #expect(AsyncFuncletIndex.completionBlockRegisters(ofThunk: thunk("@guaranteed Swift.Int", result: "Swift.Int")) == nil)
    #expect(AsyncFuncletIndex.completionBlockRegisters(ofThunk: thunk("Swift.Int", result: "Swift.Int")) == nil)
    // Eight formals: the last is on the stack.
    let eight = Array(repeating: "@unowned Swift.Int", count: 8).joined(separator: ", ")
    #expect(AsyncFuncletIndex.completionBlockRegisters(ofThunk: thunk(eight, result: "Swift.Int")) == nil)
    let seven = Array(repeating: "@unowned Swift.Int", count: 7).joined(separator: ", ")
    #expect(AsyncFuncletIndex.completionBlockRegisters(ofThunk: thunk(seven, result: "Swift.Int"))?.count == 8)
    // Any other function, whatever its name holds.
    #expect(AsyncFuncletIndex.completionBlockRegisters(
        ofThunk: "M.f @convention(block) (@unowned Swift.Int) -> () with result type Swift.Int") == nil)
    // A convention as long as `@unowned`.
    #expect(AsyncFuncletIndex.completionBlockRegisters(ofThunk: thunk("@owned   Swift.Int", result: "Swift.Int")) == nil)
    // An optional cut short.
    #expect(AsyncFuncletIndex.completionBlockRegisters(ofThunk: thunk("@unowned Swift.Optional<__C.NSError", result: "Swift.Int")) == nil)
    #expect(AsyncFuncletIndex.completionBlockRegisters(ofThunk: nil) == nil)
    // Something between the convention and the formals that is no attribute.
    #expect(AsyncFuncletIndex.completionBlockRegisters(
        ofThunk: thunkPrefix + "@convention(block) <A>(@unowned Swift.Int) -> () with result type Swift.Int") == nil)
}

@Test(arguments: ["O", "Onone", "Osize"])
func aFlaggedCompletionBlockNamesItsFormalsIfPresent(level: String) async throws {
    let path = "Fixtures/Sample/libObjCAsyncFlag.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let thunks = functions.filter { $0.displayName.hasPrefix(thunkPrefix) }
    #expect(thunks.count == 4)
    func body(_ marker: String) throws -> String {
        try #require(thunks.first { $0.displayName.contains(marker) }, "\(thunks.map(\.displayName))").renderStructured()
    }
    let zero = try body(" zero on error"), nonzero = try body(" nonzero on error")
    // The error is the block's third formal in both.
    for text in [zero, nonzero] {
        #expect(text.contains("arg3"), "\(text)")
        #expect(!text.contains("arg4"), "\(text)")
    }
    // The flag's sense is the declaration's: failure on a set bit here.
    // -Onone reloads the flag from its frame slot, and tests a register.
    if level != "Onone" { #expect(nonzero.contains("if ((arg1 & 1) == 0) {"), "\(nonzero)") }
    if level == "O" {
        for text in [zero, nonzero] {
            #expect(text.contains("mem64[x8] = arg2"), "\(text)")
            #expect(text.contains("mem64[x1] = arg3"), "\(text)")
        }
    }
    // A floating-point or struct formal: nothing is named.
    for marker in ["@unowned Swift.Double", "@unowned __C._NSRange"] {
        let text = try body(marker)
        #expect(text.range(of: #"\barg\d"#, options: .regularExpression) == nil, "\(text)")
    }
}
