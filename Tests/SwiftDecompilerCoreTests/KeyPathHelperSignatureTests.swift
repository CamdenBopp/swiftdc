import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A key path's subscript getter and setter helpers print the subscript's
/// type (`key path setter for KPH.G.subscript(KPH.Pair) -> Swift.Int :
/// …`), but take x0 = the value's or new value's address, x1 = the base's
/// address, x2 = the index packet and x3 = its size, and return nothing.
/// Read as the subscript, every helper ended `return ?`, and the -O
/// setter stored through `arg0.y`, which was the base address
/// (keypathhelper.swift; found by the sprint #200 agent).
@Test(arguments: ["libKeyPathHelper.Onone.dylib", "libKeyPathHelper.O.dylib"])
func aKeyPathSubscriptHelperIsNotReadAsTheSubscriptIfPresent(image: String) async throws {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let helpers = functions.filter {
        $0.displayName.hasPrefix("key path getter for ") || $0.displayName.hasPrefix("key path setter for ")
    }
    #expect(helpers.count == 2)
    for helper in helpers {
        let text = helper.renderStructured()
        #expect(!text.contains("return ?"), "\(text)")
        #expect(!text.contains("arg0."), "\(text)")
    }
}
