import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A selector with no colon takes no argument after the receiver and
/// `_cmd`. `[super init]` inside `initWithLimit:` listed the method's own
/// arg0, still in x2, as a third argument: `args(local_20,
/// @selector(init), arg0)` at -O2, -Os and -O0
/// (objc_super_initializer.m; reproduced by the sprint #202 agent in
/// ordinary Clang ARC output).
@Test(arguments: ["libObjCSuperInitializer.dylib", "libObjCSuperInitializer.Os.dylib",
                  "libObjCSuperInitializer.O0.dylib"])
func aNullarySelectorSendTakesNoArgumentIfPresent(image: String) async throws {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let listing = functions.map { $0.render() }.joined(separator: "\n")
    #expect(listing.contains("@selector(init))"), "\(listing)")
    #expect(!listing.contains("@selector(init), "), "\(listing)")
}

/// A stub send (`objc_msgSend$copy`) loads its own selector, so x1 is
/// unknown at the call; the nullary list stops at the receiver, as a
/// positional list does, rather than ending in `?`. It used to carry a
/// stale x2: `args(arg0, ?, arg0)` (libAsyncLoopCount.O 0x1428).
@Test func aNullaryStubSendListsOnlyItsReceiverIfPresent() async throws {
    let path = "Fixtures/Sample/libAsyncLoopCount.O.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let listing = functions.map { $0.render() }.joined(separator: "\n")
    #expect(listing.contains("→ objc_msgSend$copy  args(arg0)"), "\(listing)")
    #expect(!listing.contains("objc_msgSend$copy  args(arg0, "), "\(listing)")
}
