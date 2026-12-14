import Testing
import Foundation
@testable import SwiftDecompilerCore

/// Sprint 220 (X06). A `Dictionary` parameter whose key or value can
/// never be a class has native storage, whose count is the word after
/// the heap header (dictcount.swift). `d.count &+ 1` loaded
/// `[x0 + 0x10]` and rendered `return ?`.
private func dictionaryCountBodies(_ image: String) async throws -> [String: [String]]? {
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

@Test(arguments: ["libDictCount.dylib", "libDictCount.Osize.dylib"])
func aNativeDictionaryParametersCountIsNamedIfPresent(image: String) async throws {
    guard let bodies = try await dictionaryCountBodies(image) else { return }
    func body(_ name: String) throws -> [String] { try #require(bodies[name], "\(bodies.keys.sorted())") }
    #expect(try body("DictCount.dictCountPlus(Swift.Dictionary<Swift.Int, Swift.Int>) -> Swift.Int")
        .contains("return (arg0.count + 1)"))
    #expect(try body("DictCount.dictIsEmpty(Swift.Dictionary<Swift.String, Swift.Double>) -> Swift.Bool")
        .contains("return (arg0.count == 0)"))
    // A value-type key alone proves it, and so does a value-type value.
    #expect(try body("DictCount.dictValueClass(Swift.Dictionary<Swift.String, DictCount.DCNode>) -> Swift.Int")
        .contains("return (arg0.count + 3)"))
    #expect(try body("DictCount.dictKeyClass(Swift.Int, Swift.Dictionary<DictCount.DCKey, Swift.Int>) -> Swift.Int")
        .contains("return (arg1.count * arg0)"))
}

/// What is no count: a dictionary that may be bridged,
/// and generic, Optional and inout dictionaries.
@Test(arguments: ["libDictCount.dylib", "libDictCount.Osize.dylib"])
func aWordThatIsNoNativeDictionaryCountIsNotNamedIfPresent(image: String) async throws {
    guard let bodies = try await dictionaryCountBodies(image) else { return }
    for name in [
        "DictCount.dictClassBoth(Swift.Dictionary<DictCount.DCKey, DictCount.DCNode>) -> Swift.Int",
        "DictCount.dictGeneric<A, B where A: Swift.Hashable>(Swift.Dictionary<A, B>) -> Swift.Int",
        "DictCount.dictOptional(Swift.Optional<Swift.Dictionary<Swift.Int, Swift.Int>>) -> Swift.Int",
        "DictCount.dictInout(inout Swift.Dictionary<Swift.Int, Swift.Int>) -> Swift.Int",
    ] {
        let body = try #require(bodies[name], "\(bodies.keys.sorted())")
        #expect(!body.contains { $0.range(of: #"arg\d+\.count\b"#, options: .regularExpression) != nil }, "\(name): \(body)")
    }
    // The capacity is its own word, and is named as the capacity.
    let capacity = try #require(bodies["DictCount.dictCapacity(Swift.Dictionary<Swift.Int, Swift.Int>) -> Swift.Int"])
    #expect(capacity.contains("return (arg0.capacity + 2)"), "\(capacity)")
}

/// -Onone calls the getter, and stays as it was.
@Test func anUnoptimizedDictionaryCountIsItsGetterIfPresent() async throws {
    guard let bodies = try await dictionaryCountBodies("libDictCount.Onone.dylib") else { return }
    let body = try #require(bodies["DictCount.dictCountPlus(Swift.Dictionary<Swift.Int, Swift.Int>) -> Swift.Int"])
    #expect(body.contains("return (Swift.Dictionary.count.getter(arg0) + 1)"), "\(body)")
}

/// The storage layout belongs to `Swift.Dictionary<K, V>` with a listed
/// `K` or `V` only.
@Test func onlyADictionaryWithAValueTypeKeyOrValueHasAStorageMap() throws {
    func map(_ type: String) -> FieldMap? { ClassParameterFieldIndex.nativeDictionaryStorageMap(ofParameterType: type) }
    let ints = try #require(map("Swift.Dictionary<Swift.Int, Swift.Int>"))
    #expect(ints.fields.map { "\($0.name) \($0.offset) \($0.bytes)" } == ["count 16 8", "capacity 24 8"])
    #expect(map("Swift.Dictionary<Swift.String, A.K>") != nil)
    #expect(map("Swift.Dictionary<A.K, Swift.UInt8>") != nil)
    #expect(map("Swift.Dictionary<Swift.Array<A.K>, Swift.Int>") != nil)
    for type in ["Swift.Dictionary<A.K, A.V>", "Swift.Dictionary<A, B>", "Swift.Dictionary<Swift.AnyHashable, Any>",
                 // The listed type is nested, and is neither the key nor the value.
                 "Swift.Dictionary<A.K, Swift.Array<Swift.Int>>", "Swift.Dictionary<A.Box<Swift.Int, Swift.Int>, A.V>",
                 "Swift.Optional<Swift.Dictionary<Swift.Int, Swift.Int>>", "inout Swift.Dictionary<Swift.Int, Swift.Int>",
                 "Swift.Dictionary<Swift.Int, Swift.Int>.Index", "Swift.Dictionary<Swift.Int, Swift.Int>.Keys",
                 "Swift.Dictionary<Swift.Int>", "Swift.Dictionary<Swift.Int, Swift.Int, Swift.Int>",
                 "Swift.Array<Swift.Int>", "Swift.Set<Swift.Int>", "A.Pair<Swift.Int, Swift.Int>",
                 // As long as `Swift.Dictionary<` and no dictionary.
                 "MyModule.Pairing<Swift.Int, Swift.Int>",
                 "Swift.Dictionary<Swift.Int, Swift.Int"] {
        #expect(map(type) == nil, "\(type)")
    }
    // An array is not laid out by the dictionary's rule, nor the reverse.
    #expect(ClassParameterFieldIndex.nativeArrayStorageMap(ofParameterType: "Swift.Dictionary<Swift.Int, Swift.Int>") == nil)
}
