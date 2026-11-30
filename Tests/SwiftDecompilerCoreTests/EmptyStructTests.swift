import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint L02-b. A struct of no stored properties travels in no register.
/// The layout builder dropped every type with no fields, so an empty
/// struct had no record and a formal of it was unplaced: `after(_ e:
/// Empty, _ k: Int)`, `k &+ 3`, rendered `return ?` and its caller
/// `after(?, ?)`. emptystruct.swift states each function's true result.
private let images = ["libEmptyStruct.dylib", "libEmptyStruct.opt.dylib", "libEmptyStruct.size.dylib",
                      "libEmptyStruct.noreflection.dylib"]

private func text(_ name: String, in image: String) async throws -> String? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix("EmptyStruct.\(name)(") }, "\(name) in \(image)")
    return function.renderStructured().components(separatedBy: "\n").dropFirst().dropLast()
        .map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
}

/// The empty formal takes no register and keeps its source position: the
/// formals around it are named by their own indices.
@Test(arguments: images)
func anEmptyStructFormalTakesNoRegisterIfPresent(image: String) async throws {
    guard let after = try await text("after", in: image) else { return }
    let between = try #require(try await text("between", in: image))
    if image.contains(".opt") {
        // The dead empty formal is dropped; what is left is passed on.
        #expect(after.hasSuffix("EmptyStruct.after(arg1)"), "\(after)")
        #expect(between.hasSuffix("EmptyStruct.between(arg0, arg2)"), "\(between)")
    } else {
        #expect(after == "return (arg1 + 3)")
        #expect(between == "return (arg0 - arg2)")
        guard !image.contains(".size") else { return }
        let caller = try #require(try await text("caller", in: image))
        #expect(caller.contains("EmptyStruct.after(?, arg0)"), "\(caller)")
    }
    // An empty class is a reference, one register, as it was.
    #expect(try await text("afterHollow", in: image) == "return (arg1 + 9)")
}

/// A struct that lays out no fields because the image kept no property
/// reflection is not empty: its descriptor still counts its fields. Solo
/// is one register there, of a layout this does not have, and declines.
@Test func aStructWithUnreflectedFieldsIsNotEmptyIfPresent() async throws {
    guard let solo = try await text("afterSolo", in: "libEmptyStruct.noreflection.dylib") else { return }
    #expect(solo == "return ?")
    #expect(try await text("afterWrapped", in: "libEmptyStruct.noreflection.dylib") == "return ?")
    #expect(try await text("afterMixed", in: "libEmptyStruct.noreflection.dylib") == "return ?")
    // With reflection each is placed.
    #expect(try await text("afterSolo", in: "libEmptyStruct.dylib") == "return (arg0.a + arg1)")
    #expect(try await text("afterWrapped", in: "libEmptyStruct.dylib") == "return (arg1 + 5)")
    #expect(try await text("afterMixed", in: "libEmptyStruct.dylib") == "return (arg1 * arg0.n)")
}

/// The proof: no fields by the descriptor's own count, none laid out, no
/// bytes, and not generic.
@Test func anEmptyStructIsProvenByItsDescriptor() {
    #expect(FieldMapBuilder.isProvenEmptyStruct(fieldCount: 0, isGeneric: false, laidOutFields: 0, size: 0))
    #expect(!FieldMapBuilder.isProvenEmptyStruct(fieldCount: 1, isGeneric: false, laidOutFields: 0, size: 0))
    #expect(!FieldMapBuilder.isProvenEmptyStruct(fieldCount: 0, isGeneric: true, laidOutFields: 0, size: 0))
    #expect(!FieldMapBuilder.isProvenEmptyStruct(fieldCount: 0, isGeneric: false, laidOutFields: 1, size: 0))
    #expect(!FieldMapBuilder.isProvenEmptyStruct(fieldCount: 0, isGeneric: false, laidOutFields: 0, size: 8))
}
