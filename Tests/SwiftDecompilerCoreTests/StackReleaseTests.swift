import Foundation
import Testing
@testable import SwiftDecompilerCore

private func structured(_ name: String, level: String) async throws -> String? {
    let path = "Fixtures/Sample/libStackRelease.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    return try #require(functions.first { $0.displayName.hasPrefix("StackRelease.\(name)") }, "no \(name)").renderStructured()
}

/// stackrelease.swift at -O and -Osize. The last release of a
/// stack-promoted object runs its deinit (`note(2)`), so hiding it as
/// bookkeeping dropped an observable effect between `touch` and
/// `note(3)`. The release stays, in place, naming the object.
@Test(arguments: ["O", "Osize"])
func aStackObjectsReleaseStaysAStatementIfPresent(level: String) async throws {
    guard let scoped = try await structured("scoped(", level: level) else { return }
    #expect(scoped.contains("let r0 = swift_initStackObject("), Comment(rawValue: scoped))
    let release = try #require(scoped.range(of: "swift_release(r0)"), Comment(rawValue: scoped))
    let after = try #require(scoped.range(of: "StackRelease.note(3)"), Comment(rawValue: scoped))
    #expect(release.upperBound <= after.lowerBound, Comment(rawValue: scoped))
}

/// Not claimed: the release of a field's old value is no stack object's,
/// and the -Onone object is on the heap, where the caller cannot prove the
/// release is the last.
@Test(arguments: ["Onone", "O", "Osize"])
func otherReleasesStayHiddenIfPresent(level: String) async throws {
    guard let field = try await structured("heapField(", level: level),
          let scoped = try await structured("scoped(", level: level) else { return }
    #expect(!field.contains("swift_release"), Comment(rawValue: field))
    if level == "Onone" { #expect(!scoped.contains("swift_release"), Comment(rawValue: scoped)) }
}

private func structured(cFunction name: String, in library: String) async throws -> String? {
    let path = "Fixtures/Sample/\(library).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    return try #require(functions.first { $0.displayName == "_\(name)" }, "no \(name)").renderStructured()
}

/// stackreleaseclient.c: a retain and two releases of libswiftCore's
/// stack object. Either release can be the last, so both stay; the
/// retain is bookkeeping. A heap object's release proves nothing and
/// stays hidden, and so does the release of the result from a library
/// that only shares the entry point's name.
@Test func onlyLibswiftCoresStackObjectKeepsItsReleasesIfPresent() async throws {
    guard let core = try await structured(cFunction: "coreStack", in: "libStackReleaseCore"),
          let heap = try await structured(cFunction: "coreHeap", in: "libStackReleaseCore"),
          let fake = try await structured(cFunction: "fakeStack", in: "libStackReleaseFakeClient") else { return }
    #expect(!heap.contains("swift_release"), Comment(rawValue: heap))
    #expect(core.components(separatedBy: "swift_release(r0)").count == 3, Comment(rawValue: core))
    #expect(!core.contains("swift_retain"), Comment(rawValue: core))
    #expect(!fake.contains("swift_release"), Comment(rawValue: fake))
}
