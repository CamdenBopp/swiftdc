import Testing
import Foundation
@testable import SwiftDecompilerCore

/// Sprint 219 (X05). An `Array` parameter whose element is never a class
/// or Objective-C existential has native storage, whose count is the
/// word after the heap header (arraycount.swift). `a.count &+ 1` loaded
/// `[x0 + 0x10]` and rendered `return ?`.
private func arrayCountBodies(_ image: String) async throws -> [String: [String]]? {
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

@Test(arguments: ["libArrayCount.dylib", "libArrayCount.Osize.dylib"])
func aNativeArrayParametersCountIsNamedIfPresent(image: String) async throws {
    guard let bodies = try await arrayCountBodies(image) else { return }
    func body(_ name: String) throws -> [String] { try #require(bodies[name], "\(bodies.keys.sorted())") }
    #expect(try body("ArrayCount.countPlus(Swift.Array<Swift.Int>) -> Swift.Int").contains("return (arg0.count + 1)"))
    #expect(try body("ArrayCount.isEmptyInts(Swift.Array<Swift.Int>) -> Swift.Bool").contains("return (arg0.count == 0)"))
    #expect(try body("ArrayCount.countStrings(Swift.Array<Swift.String>) -> Swift.Int").contains("return (arg0.count + 2)"))
    // The array is the second parameter, in x1.
    #expect(try body("ArrayCount.second(Swift.Int, Swift.Array<Swift.Double>) -> Swift.Int").contains("return (arg1.count * arg0)"))
}

/// What is no count: the capacity word, an array that may be bridged, a
/// generic element, an Optional or inout array, and a one-pointer struct.
@Test(arguments: ["libArrayCount.dylib", "libArrayCount.Osize.dylib"])
func aWordThatIsNoNativeCountIsNotNamedIfPresent(image: String) async throws {
    guard let bodies = try await arrayCountBodies(image) else { return }
    for name in [
        "ArrayCount.capacityOf(Swift.Array<Swift.Int>) -> Swift.Int",
        "ArrayCount.countObjects(Swift.Array<ArrayCount.ACNode>) -> Swift.Int",
        "ArrayCount.countGeneric<A>(Swift.Array<A>) -> Swift.Int",
        "ArrayCount.countOptional(Swift.Optional<Swift.Array<Swift.Int>>) -> Swift.Int",
        "ArrayCount.countInout(inout Swift.Array<Swift.Int>) -> Swift.Int",
        "ArrayCount.wrapWord(ArrayCount.ACWrap) -> Swift.Int",
    ] {
        let body = try #require(bodies[name], "\(bodies.keys.sorted())")
        #expect(!body.contains { $0.range(of: #"arg\d+\.count\b"#, options: .regularExpression) != nil }, "\(name): \(body)")
    }
    #expect(try #require(bodies["ArrayCount.capacityOf(Swift.Array<Swift.Int>) -> Swift.Int"]).contains("return ?"))
    // An array's second word is the capacity shifted with a flag: no field.
    #expect(!(try #require(bodies["ArrayCount.capacityOf(Swift.Array<Swift.Int>) -> Swift.Int"])).contains { $0.range(of: #"arg\d+\.capacity\b"#, options: .regularExpression) != nil })
}

/// -Onone calls the getter, and stays as it was.
@Test func anUnoptimizedArrayCountIsItsGetterIfPresent() async throws {
    guard let bodies = try await arrayCountBodies("libArrayCount.Onone.dylib") else { return }
    let body = try #require(bodies["ArrayCount.countPlus(Swift.Array<Swift.Int>) -> Swift.Int"])
    #expect(body.contains("return (Swift.Array.count.getter(arg0) + 1)"), "\(body)")
}

/// The storage layout belongs to `Swift.Array<E>` for a listed `E` only.
@Test func onlyANativeElementArrayHasAStorageMap() throws {
    func map(_ type: String) -> FieldMap? { ClassParameterFieldIndex.nativeArrayStorageMap(ofParameterType: type) }
    let ints = try #require(map("Swift.Array<Swift.Int>"))
    #expect(ints.fields.map { "\($0.name) \($0.offset) \($0.bytes)" } == ["count 16 8"])
    #expect(map("Swift.Array<Swift.String>") != nil)
    for type in ["Swift.Array<A.K>", "Swift.Array<A>", "Swift.Array<Swift.AnyObject>", "Swift.Array<Swift.Array<Swift.Int>>",
                 "Swift.Optional<Swift.Array<Swift.Int>>", "inout Swift.Array<Swift.Int>", "Swift.ContiguousArray<Swift.Int>",
                 "Swift.Array<Swift.Int>.Index", "Swift.Set<Swift.Int>", "Swift.Int",
                 // As long as `Swift.Array<` and no array; cut off before its `>`.
                 "Swift.Range<Swift.Int>", "Swift.Slice<Swift.Int>", "Swift.Array<Swift.Int8"] {
        #expect(map(type) == nil, "\(type)")
    }
}
