import Foundation
import Testing
@testable import SwiftDecompilerCore

/// An executor hop names the call that produced its executor. Where that
/// call is already bound (`let r1 = …`), the hop spelled it a second time
/// and the function read as calling it twice: the binary has one `bl`.
@Test func aHopNamesItsExecutorsBindingIfPresent() async throws {
    let path = "Fixtures/Sample/async-isolation-O-concurrent-oracle"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let main = try #require(functions.first {
        $0.displayName.hasPrefix("function signature specialization <Arg[0] = Dead> of static main.Oracle.main()")
    })
    let text = main.renderStructured()
    let getter = "dispatch thunk of Swift.Actor.unownedExecutor.getter(self: r0)"
    #expect(text.contains("let r1 = \(getter)\n"), Comment(rawValue: text))
    #expect(text.contains("await hop_to_executor(r1)\n"), Comment(rawValue: text))
    #expect(text.components(separatedBy: getter).count == 2, Comment(rawValue: text))
}
