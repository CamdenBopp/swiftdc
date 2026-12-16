import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A name that starts with two underscores is reserved to the
/// implementation, and that says nothing of its parameters. Such an import
/// with no declaration was laid out from whatever the registers held:
/// reservedimport.c calls `__ri_hook()` right after `ri_g(a)` and it read
/// `__ri_hook(ri_g(…))`, and `__ri_enter()` read `__ri_enter(arg0, arg1)`,
/// the function's own parameters.
@Test func aReservedNameBoundsNoParametersIfPresent() async throws {
    let path = "Fixtures/Sample/libReservedImport.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    func lines(_ symbol: String) throws -> [String] {
        try #require(functions.first { $0.symbol == symbol }, "\(symbol)").renderStructured()
            .components(separatedBy: "\n").dropFirst().dropLast().map { $0.trimmingCharacters(in: .whitespaces) }
    }
    #expect(try lines("_ri_hook_after") == ["ri_g(…)", "__ri_hook(…)", "__ri_hook2(…)", "return // x0 = ?"])
    #expect(try lines("_ri_hook_keep").first == "__ri_enter(…)")
}

/// The fortified string functions are reserved names with a declaration:
/// each takes its plain function's arguments and the destination's object
/// size (secure/_string.h), and libSystem provides them.
@Test func theFortifiedStringFunctionsHaveTheirArity() {
    let arities = ["__strcpy_chk": 3, "__stpcpy_chk": 3, "__strcat_chk": 3,
                   "__memcpy_chk": 4, "__memmove_chk": 4, "__memset_chk": 4, "__strncpy_chk": 4,
                   "__stpncpy_chk": 4, "__strncat_chk": 4, "__strlcpy_chk": 4, "__strlcat_chk": 4,
                   "__memccpy_chk": 5]
    for (name, arity) in arities.sorted(by: { $0.key < $1.key }) {
        #expect(DisassembledFunction.knownCArity(of: name) == arity, "\(name)")
        #expect(NonThrowingABIProviders.permits(name, from: "/usr/lib/libSystem.B.dylib"), "\(name)")
    }
}
