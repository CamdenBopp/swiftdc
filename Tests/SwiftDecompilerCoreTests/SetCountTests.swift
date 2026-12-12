import Testing
import Foundation
@testable import SwiftDecompilerCore

/// Sprint 221 (X07). A `Set` parameter whose element can never be a
/// class has native storage, whose count is the word after the heap
/// header (setcount.swift). `s.count &+ 1` loaded `[x0 + 0x10]` and
/// rendered `return ?`.
private func setCountBodies(_ image: String) async throws -> [String: [String]]? {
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

@Test(arguments: ["libSetCount.dylib", "libSetCount.Osize.dylib"])
func aNativeSetParametersCountIsNamedIfPresent(image: String) async throws {
    guard let bodies = try await setCountBodies(image) else { return }
    func body(_ name: String) throws -> [String] { try #require(bodies[name], "\(bodies.keys.sorted())") }
    #expect(try body("SetCount.setCountPlus(Swift.Set<Swift.Int>) -> Swift.Int").contains("return (arg0.count + 1)"))
    #expect(try body("SetCount.setIsEmpty(Swift.Set<Swift.String>) -> Swift.Bool").contains("return (arg0.count == 0)"))
    #expect(try body("SetCount.setSecond(Swift.Int, Swift.Set<Swift.Double>) -> Swift.Int").contains("return (arg1.count * arg0)"))
}

/// What is no count: a set that may be bridged, and
/// generic, Optional and inout sets.
@Test(arguments: ["libSetCount.dylib", "libSetCount.Osize.dylib"])
func aWordThatIsNoNativeSetCountIsNotNamedIfPresent(image: String) async throws {
    guard let bodies = try await setCountBodies(image) else { return }
    for name in [
        "SetCount.setObjects(Swift.Set<SetCount.SCKey>) -> Swift.Int",
        "SetCount.setGeneric<A where A: Swift.Hashable>(Swift.Set<A>) -> Swift.Int",
        "SetCount.setOptional(Swift.Optional<Swift.Set<Swift.Int>>) -> Swift.Int",
        "SetCount.setInout(inout Swift.Set<Swift.Int>) -> Swift.Int",
    ] {
        let body = try #require(bodies[name], "\(bodies.keys.sorted())")
        #expect(!body.contains { $0.range(of: #"arg\d+\.count\b"#, options: .regularExpression) != nil }, "\(name): \(body)")
    }
    // The capacity is its own word, and is named as the capacity.
    let capacity = try #require(bodies["SetCount.setCapacity(Swift.Set<Swift.Int>) -> Swift.Int"])
    #expect(capacity.contains("return (arg0.capacity + 2)"), "\(capacity)")
}

/// -Onone calls the getter, and stays as it was.
@Test func anUnoptimizedSetCountIsItsGetterIfPresent() async throws {
    guard let bodies = try await setCountBodies("libSetCount.Onone.dylib") else { return }
    let body = try #require(bodies["SetCount.setCountPlus(Swift.Set<Swift.Int>) -> Swift.Int"])
    #expect(body.contains("return (Swift.Set.count.getter(arg0) + 1)"), "\(body)")
}

/// The storage layout belongs to `Swift.Set<E>` for a listed `E` only.
@Test func onlyASetOfAValueTypeHasAStorageMap() throws {
    func map(_ type: String) -> FieldMap? { ClassParameterFieldIndex.nativeSetStorageMap(ofParameterType: type) }
    let ints = try #require(map("Swift.Set<Swift.Int>"))
    #expect(ints.fields.map { "\($0.name) \($0.offset) \($0.bytes)" } == ["count 16 8", "capacity 24 8"])
    #expect(map("Swift.Set<Swift.String>") != nil)
    for type in ["Swift.Set<A.K>", "Swift.Set<A>", "Swift.Set<Swift.AnyHashable>", "Swift.Set<Swift.Set<Swift.Int>>",
                 "Swift.Optional<Swift.Set<Swift.Int>>", "inout Swift.Set<Swift.Int>", "Swift.Set<Swift.Int>.Index",
                 "Swift.Array<Swift.Int>", "Swift.Dictionary<Swift.Int, Swift.Int>", "Swift.Int",
                 // As long as `Swift.Set<` and no set; cut off before its `>`.
                 "A.Wrapper<Swift.Int>", "Swift.Set<Swift.Int8"] {
        #expect(map(type) == nil, "\(type)")
    }
    // A set is not laid out by the array's rule or the dictionary's.
    #expect(ClassParameterFieldIndex.nativeArrayStorageMap(ofParameterType: "Swift.Set<Swift.Int>") == nil)
    #expect(ClassParameterFieldIndex.nativeDictionaryStorageMap(ofParameterType: "Swift.Set<Swift.Int>") == nil)
}
