import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint F02-a, a guard: not reproduced. A five-word struct's receiver is
/// its address in x20 for a borrowing, a nonmutating and a mutating method
/// alike. A method that only loads through it renders its reads and no
/// store, one that stores renders the store, and a value read before a
/// store is not printed as the field after it. indirectself.swift states
/// the true behaviour.
private let unoptimized = "libIndirectSelf.dylib"
private let images = [unoptimized, "libIndirectSelf.opt.dylib", "libIndirectSelf.size.dylib"]

private func body(_ name: String, in image: String) async throws -> String? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix("IndirectSelf.Five.\(name)(") }, "\(name) in \(image)")
    return function.renderStructured().components(separatedBy: "\n").dropFirst().dropLast()
        .map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
}

/// Reads only: every field named, and no assignment invented.
@Test(arguments: images)
func aReadOnlyIndirectReceiverRendersNoStoreIfPresent(image: String) async throws {
    guard let sum = try await body("sum", in: image) else { return }
    for field in ["self.a", "self.b", "self.c", "self.d", "self.e"] { #expect(sum.contains(field), "\(sum)") }
    let plain = try #require(try await body("plain", in: image))
    #expect(plain == (image == unoptimized ? "return ((self.a + self.e) + arg0)" : "return ((self.a + arg0) + self.e)"))
    for text in [sum, plain] {
        #expect(!text.contains(" = ") && !text.contains("+= ") && text.hasPrefix("return "), "\(text)")
    }
}

/// A mutating method's store is the store it makes, and only that one.
@Test(arguments: images)
func aMutatingIndirectReceiverRendersItsStoreIfPresent(image: String) async throws {
    guard let bump = try await body("bump", in: image) else { return }
    #expect(bump == "self.c += 1")
    // `let old = e; e = k; return old`: after the store, the register that
    // read e holds the old value, which `self.e` no longer names.
    let swap = try #require(try await body("swap", in: image))
    #expect(swap.hasPrefix("self.e = arg0"), "\(swap)")
    #expect(!swap.contains("return self.e") && !swap.contains("return arg0"), "\(swap)")
}
