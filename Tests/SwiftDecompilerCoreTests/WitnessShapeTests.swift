import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint G01-b. A generic function calls a requirement through the
/// witness table it was passed. An image built without library evolution
/// keeps no method descriptor symbols, so the requirement had no name and
/// `u.n()` rendered `indirect_call(?, recovered_args: [type metadata for B,
/// ?, …])`. The protocol descriptor still gives the requirement's index
/// and kind. witnessshape.swift states each function's true call.
private let unoptimized = "libWitnessShape.dylib"
private let images = [unoptimized, "libWitnessShape.opt.dylib", "libWitnessShape.size.dylib"]

private func text(_ name: String, in image: String) async throws -> String? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix("WitnessShape.\(name)<") }, "\(name) in \(image)")
    return function.renderStructured().components(separatedBy: "\n").dropFirst().dropLast()
        .map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
}

/// The call is named by the protocol, the requirement's index and kind and
/// the parameter it is a witness for, with the receiver it passes in x20.
/// Self's metadata and table, which every witness takes last, are not
/// source arguments; the registers before them are the formals. No kind
/// is known to take nothing more: a getter may be a subscript's, with an
/// index in a floating-point register.
@Test(arguments: images)
func aGenericWitnessCallIsNamedByItsRequirementsShapeIfPresent(image: String) async throws {
    guard let second = try await text("second", in: image) else { return }
    #expect(second == "return WitnessShape.P requirement 1 (method) witness for A(self: arg0, arg1, …)")
    #expect(try await text("third", in: image) == "return WitnessShape.P requirement 2 (getter) witness for A(self: arg0, …)")
    let both = try #require(try await text("both", in: image))
    #expect(both.contains("WitnessShape.P requirement 0 (method) witness for A(self: arg0, …)"), "\(both)")
    #expect(both.contains("WitnessShape.P requirement 0 (method) witness for B(self: arg1, …)"), "\(both)")
    #expect(!both.contains("type metadata for"), "\(both)")
    guard !image.contains("size") else { return }
    // At -Osize this call is an outlined fragment's.
    #expect(try await text("first", in: image)
        == "return WitnessShape.P requirement 0 (method) witness for B(self: arg1, …)")
}

/// A marker protocol has no table and a same-type requirement no second
/// metadata: where a table per requirement would misplace P's, the call
/// is not named.
@Test(arguments: images)
func aRequirementWithNoTableLeavesTheCallUnnamedIfPresent(image: String) async throws {
    guard let marked = try await text("marked", in: image) else { return }
    #expect(!marked.contains("witness for"), "\(marked)")
    let same = try #require(try await text("same", in: image))
    #expect(!same.contains("witness for"), "\(same)")
}

/// The name's shape: a generic parameter's witness with an index and a
/// kind, and nothing else.
@Test func aShapeNamedWitnessIsRecognisedByItsWholeName() {
    let shape = Disassembler.genericShapeWitness("M.P requirement 12 (getter) witness for B")
    #expect(shape?.subject == "B" && shape?.kind == "getter")
    #expect(Disassembler.genericShapeWitness("M.Outer.P requirement 0 (method) witness for A1")?.subject == "A1")
    // An existential's witness is for an argument; a requirement with a
    // name has its signature; a value witness is another table.
    #expect(Disassembler.genericShapeWitness("M.P requirement 0 (method) witness for arg0") == nil)
    #expect(Disassembler.genericShapeWitness("M.P.n() witness for B") == nil)
    #expect(Disassembler.genericShapeWitness("initializeWithCopy value witness for B") == nil)
    #expect(Disassembler.genericShapeWitness("M.P requirement 0 (method) witness for B extra") == nil)
    #expect(Disassembler.genericShapeWitness("requirement 0 (method) witness for B") == nil)
    #expect(Disassembler.genericShapeWitness("M.P requirement 0 (method) witness for a1") == nil)
    #expect(Disassembler.genericShapeWitness("M.P requirement x (method) witness for B") == nil)
    #expect(Disassembler.genericShapeWitness("M.P requirement  (method) witness for B") == nil)
    #expect(Disassembler.genericShapeWitness("M.P requirement 0 (Method) witness for B") == nil)
    #expect(Disassembler.genericShapeWitness("M.P demand 0 (method) witness for B") == nil)
    #expect(Disassembler.genericShapeWitness("M.P requirement 0 (method) witness of B") == nil)
    #expect(Disassembler.genericShapeWitness("B") == nil)
    #expect(Disassembler.genericShapeWitness("") == nil)
    // The pair that ends the formals: the subject's metadata with a table
    // right after it.
    let a = AbstractValue.genericMetadata("A"), b = AbstractValue.genericMetadata("B")
    let table = AbstractValue.genericWitnessTable(1)
    #expect(Disassembler.trailingWitnessPair(in: [b, table], subject: "B") == 0)
    #expect(Disassembler.trailingWitnessPair(in: [.argument(1), b, table], subject: "B") == 1)
    #expect(Disassembler.trailingWitnessPair(in: [a, .genericWitnessTable(0), b, table], subject: "B") == 2)
    #expect(Disassembler.trailingWitnessPair(in: [b, .argument(0), b, table], subject: "B") == 2)
    #expect(Disassembler.trailingWitnessPair(in: [a, table], subject: "B") == nil)
    #expect(Disassembler.trailingWitnessPair(in: [b], subject: "B") == nil)
    #expect(Disassembler.trailingWitnessPair(in: [], subject: "B") == nil)
}
