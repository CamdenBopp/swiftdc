import Foundation
import Testing
@testable import SwiftDecompilerCore

private func indirectTypedAwaitImage(_ level: String) -> String {
    "Fixtures/Sample/libIndirectTypedAwait.\(level).dylib"
}

private func funclets(_ level: String) async throws -> ((String) -> String)? {
    let path = indirectTypedAwaitImage(level)
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    return { name in
        functions.filter { $0.displayName.contains("IndirectTypedAwait.\(name)(") && $0.asyncFunclet != nil }
            .map { $0.renderStructured() }.joined(separator: "\n")
    }
}

/// indirecttypedawait.swift, `useLarge`: `largeAsync` returns an Int and
/// throws a five-word error, which goes through a buffer. x0 is the result
/// where the callee returned and nothing where it threw, so the await
/// binds a name that reaches `onValue` and never `onError`.
@Test(arguments: ["Onone", "O"])
func anIndirectTypedErrorAwaitNamesItsResultOnTheReturnEdgeOnlyIfPresent(level: String) async throws {
    guard let text = try await funclets(level) else { return }
    let body = text("useLarge")
    #expect(body.contains("let awaited1 = await IndirectTypedAwait.largeAsync("), Comment(rawValue: body))
    #expect(body.contains("if (error == nil) {"), Comment(rawValue: body))
    #expect(body.contains("IndirectTypedAwait.onValue(awaited1)"), Comment(rawValue: body))
    #expect(body.contains("IndirectTypedAwait.onError(?)"), Comment(rawValue: body))
    #expect(!body.contains("onError(awaited1") && !body.contains("if (x20"), Comment(rawValue: body))
}

/// The controls. A four-word error is the widest that shares the result's
/// registers, a Double result is in d0, and an indirect result is in no
/// register: none of these awaits binds a name.
@Test(arguments: ["Onone", "O", "Osize"])
func anAwaitWhoseResultIsNotX0AloneBindsNoNameIfPresent(level: String) async throws {
    guard let text = try await funclets(level) else { return }
    for (name, callee) in [("useFour", "fourAsync"), ("useBig", "bigAsync"), ("useTag", "tagAsync")] {
        let body = text(name)
        #expect(body.contains("    await IndirectTypedAwait.\(callee)(?)"), Comment(rawValue: "\(name)\n\(body)"))
        #expect(!body.contains("awaited"), Comment(rawValue: "\(name)\n\(body)"))
    }
    let real = text("useReal")
    #expect(!real.contains("awaited"), Comment(rawValue: real))
    if level != "Osize" {
        #expect(real.contains("    await IndirectTypedAwait.realAsync(?)"), Comment(rawValue: real))
    }
}
