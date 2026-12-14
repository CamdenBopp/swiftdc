import Foundation
import Testing
@testable import SwiftDecompilerCore

/// compiler-rt's 128-bit division helpers have reserved names, so since
/// a reserved name stopped implying an arity their calls read `(…)`:
/// intmath's `divFull` went from `__divti3(arg1, arg0, arg2, (arg2 >>ˢ
/// 63))` to `__divti3(…)`. Each takes two 128-bit integers, four words.
@Test func the128BitDivisionHelpersTakeTwoDoublewordsIfPresent() async throws {
    for image in ["libFullWidthDivide.O.dylib", "libFullWidthDivide.Osize.dylib"] {
        let path = "Fixtures/Sample/\(image)"
        guard FileManager.default.fileExists(atPath: path) else { return }
        let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
        func lines(_ name: String) throws -> [String] {
            try #require(functions.first { $0.displayName.hasPrefix("FullWidthDivide.\(name)(") }, "\(image) \(name)")
                .renderStructured().components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        }
        #expect(try lines("signedQuotient").contains("let r0 = __divti3(arg1, arg0, arg2, (arg2 >>ˢ 63))"), "\(image)")
        #expect(try lines("unsignedQuotient").contains("return __udivti3(arg1, arg0, arg2, 0)"), "\(image)")
    }
}

@Test func the128BitDivisionHelpersHaveTheirArity() {
    for name in ["__divti3", "__udivti3", "__modti3", "__umodti3"] {
        #expect(DisassembledFunction.knownCArity(of: name) == 4, "\(name)")
        #expect(NonThrowingABIProviders.permits(name, from: "/usr/lib/libSystem.B.dylib"), "\(name)")
    }
}
