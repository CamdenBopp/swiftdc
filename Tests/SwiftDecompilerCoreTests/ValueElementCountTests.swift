import Testing
import Foundation
@testable import SwiftDecompilerCore

/// A collection whose element is a struct or enum of the image has
/// native storage as one of `Int` has (valueelementcount.swift):
/// `points.count &+ 1` on `[VEPoint]` rendered `return ?`.
private func valueElementBodies(_ image: String) async throws -> [String: [String]]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    var bodies: [String: [String]] = [:]
    for function in functions {
        bodies[function.displayName] = function.renderStructured().components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    return bodies
}

@Test(arguments: ["libValueElementCount.dylib", "libValueElementCount.Osize.dylib"])
func aCollectionOfAnImageValueTypeNamesItsCountIfPresent(image: String) async throws {
    guard let bodies = try await valueElementBodies(image) else { return }
    let m = "ValueElementCount"
    for (name, expected) in [
        ("\(m).countPoints(Swift.Array<\(m).VEPoint>) -> Swift.Int", "return (arg0.count + 1)"),
        ("\(m).countKinds(Swift.Array<\(m).VEKind>) -> Swift.Int", "return (arg0.count + 2)"),
        // The key is a class; the struct value proves it.
        ("\(m).countByKind(Swift.Dictionary<\(m).VEKey, \(m).VEPoint>) -> Swift.Int", "return (arg0.count + 3)"),
        ("\(m).countKindSet(Swift.Set<\(m).VEKind>) -> Swift.Int", "return (arg0.count + 4)"),
        // An Optional is an enum, and a bound generic struct a struct.
        ("\(m).countOptionalPoints(Swift.Array<Swift.Optional<\(m).VEPoint>>) -> Swift.Int", "return (arg0.count + 7)"),
        ("\(m).countBoxes(Swift.Array<\(m).VEBox<Swift.Int>>) -> Swift.Int", "return (arg0.count + 8)"),
    ] {
        let body = try #require(bodies[name], "\(bodies.keys.sorted())")
        #expect(body.contains(expected), "\(name): \(body)")
    }
}

/// A class element and a class-bound existential may be bridged.
@Test(arguments: ["libValueElementCount.dylib", "libValueElementCount.Osize.dylib"])
func aCollectionOfAClassOrExistentialIsNotNamedIfPresent(image: String) async throws {
    guard let bodies = try await valueElementBodies(image) else { return }
    let m = "ValueElementCount"
    for name in [
        "\(m).countNodes(Swift.Array<\(m).VENode>) -> Swift.Int",
        "\(m).countShapes(Swift.Array<\(m).VEShape>) -> Swift.Int",
        "\(m).countNodeSet(Swift.Set<\(m).VEKey>) -> Swift.Int",
    ] {
        let body = try #require(bodies[name], "\(bodies.keys.sorted())")
        #expect(!body.contains { $0.range(of: #"arg\d+\.count\b"#, options: .regularExpression) != nil }, "\(name): \(body)")
    }
}

/// An element is a value type by the list or by the image's evidence, and
/// a name the image also proves a class is not one.
@Test func anElementIsAValueTypeByListOrByTheImagesEvidence() {
    let index = ClassParameterFieldIndex(classTypeIndex: ClassTypeIndex(
        qualifiedClassNames: ["M.Node", "M.Both"], qualifiedNonClassNames: ["M.Point", "M.Both"]))
    #expect(index.isValueElement("Swift.Int"))
    #expect(index.isValueElement("M.Point"))
    #expect(!index.isValueElement("M.Node"))
    #expect(!index.isValueElement("M.Both"))
    #expect(!index.isValueElement("M.Unknown"))
    #expect(index.fieldMap(ofParameterType: "Swift.Array<M.Point>")?.fields.map(\.name) == ["count"])
    #expect(index.fieldMap(ofParameterType: "Swift.Set<M.Point>")?.fields.map(\.name) == ["count", "capacity"])
    #expect(index.fieldMap(ofParameterType: "Swift.Set<M.Point>") != nil)
    #expect(index.fieldMap(ofParameterType: "Swift.Dictionary<M.Node, M.Point>") != nil)
    #expect(index.fieldMap(ofParameterType: "Swift.Array<M.Node>") == nil)
    #expect(index.fieldMap(ofParameterType: "Swift.Set<M.Both>") == nil)
    #expect(index.fieldMap(ofParameterType: "Swift.Dictionary<M.Node, M.Unknown>") == nil)
}
