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

/// The -O implementations keep the flag and the error in callee-saved
/// registers across the call that projects the continuation, where the
/// text substitution stops. The tracer's value names them.
@Test func aZeroTestOfACopyKeptAcrossACallNamesItsValueIfPresent() async throws {
    let path = "Fixtures/Sample/libObjCAsyncFlag.O.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func body(_ marker: String) throws -> String {
        try #require(functions.first { $0.displayName.hasPrefix(thunkPrefix) && $0.displayName.contains(marker) })
            .renderStructured()
    }
    // `cbz w22`: fails where the low word of `ok` is zero.
    let zero = try body(" zero on error")
    #expect(zero.contains("if ((arg1 & 0xffffffff) == 0) {"), "\(zero)")
    for text in [zero, try body(" nonzero on error")] {
        #expect(text.contains("if (arg3 == 0) {"), "\(text)")
        #expect(text.range(of: #"if \([wx]\d+ [=!]= 0\)"#, options: .regularExpression) == nil, "\(text)")
    }
    // An entry with no convention has no value to name: the register stays.
    #expect(try body("@unowned Swift.Double").contains("if (x19 == 0) {"))
}

/// Where the value is not one worth printing, the register stays.
@Test func aZeroTestKeepsItsRegisterWhereTheValueReadsWorseIfPresent() async throws {
    func render(_ image: String, _ name: String) async throws -> String? {
        let path = "Fixtures/Sample/\(image)"
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        return try #require(functions.first { $0.displayName == name }).renderStructured()
    }
    // The tested byte is a select over the argument: three lines of `?:`.
    if let text = try await render("libAsyncReturn.opt.dylib", "storeEnumTagSinglePayload value witness for AsyncReturn.Mark") {
        #expect(text.contains("if (w8 == 0) {"), "\(text)")
    }
    // A call's result is the structurer's to inline or bind.
    // (issues.md `zero-test-of-call-result-prints-register`.)
    let resolve = "static DistributedLocal.Greeter.resolve(id: Distributed.LocalTestingActorID, "
        + "using: Distributed.LocalTestingDistributedActorSystem) throws -> DistributedLocal.Greeter"
    if let text = try await render("libDistributedLocal.O.dylib", resolve) {
        #expect(text.contains("if (x0 == 0) {") && !text.contains("if (!r0) {"), "\(text)")
    }
    // A value the text path half-named: the tracer's has no register in it.
    if let text = try await render("libEnumFam.Onone.dylib", "EnumFam.E256.init(rawValue: Swift.UInt16) -> Swift.Optional<EnumFam.E256>") {
        #expect(text.contains("if ((arg0 & 0xffff) != 0) {") && !text.contains("w0"), "\(text)")
    }
}

@Test func aZeroTestNamesTheOtherOperand() {
    let argument = AbstractValue.argument(3)
    #expect(Disassembler.zeroTestOperand(.binary(.equal, argument, .immediate(0))) == argument)
    #expect(Disassembler.zeroTestOperand(.binary(.notEqual, .immediate(0), argument)) == argument)
    #expect(Disassembler.zeroTestOperand(.binary(.equal, argument, .immediate(1))) == nil)
    #expect(Disassembler.zeroTestOperand(.binary(.less, argument, .immediate(0))) == nil)
    #expect(Disassembler.zeroTestOperand(.binary(.equal, .unknown, .immediate(0))) == nil)
    // A constant against zero is a decided branch, not a named test.
    #expect(Disassembler.zeroTestOperand(.binary(.equal, .immediate(16), .immediate(0))) == nil)
    #expect(Disassembler.zeroTestOperand(argument) == nil)
}
