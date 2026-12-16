import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A register holding a field of self, loaded before a store through
/// another pointer, holds the value before the store. `let old = a;
/// p.pointee = 5; return a &+ old &* 3` rendered `mem64[arg0] = 5` then
/// `return (self.a + (self.a + (self.a << 1)))`: four times the field,
/// where the truth with `p == &self.a` is `5 + 3 * old`. The compiler
/// reloads the field because the pointer may alias it; the earlier load
/// is no longer the field. pointerstorealias.swift states each result.
private func body(_ name: String) async throws -> [String]? {
    let path = "Fixtures/Sample/libPointerStoreAlias.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return nil
    }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix("PointerStoreAlias.\(name)(") }, "\(name)")
    return function.renderStructured().components(separatedBy: "\n").dropFirst()
        .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && $0 != "}" }
}

@Test func aFieldReadBeforeAPointerStoreIsNotTheFieldAfterItIfPresent() async throws {
    guard let pointer = try await body("Box.throughPointer") else { return }
    #expect(pointer == ["mem64[arg0] = 5", "return ?"])
    // Another object of the class may be self.
    #expect(try await body("Box.throughOther") == ["mem64[arg0 + 0x10] = 7", "return ?"])
}

@Test func twoReadsOfAFieldWithNoStoreBetweenAreOneValueIfPresent() async throws {
    guard let lines = try await body("Box.noStore") else { return }
    #expect(lines == ["return (self.a << 2)"])
}

@Test func aStructMutatedInPlaceForgetsAnEarlierFieldReadIfPresent() async throws {
    // `self` is an address in x20; `ldr x8, [x20]; str x9, [x0]; str x9,
    // [x20, #8]; lsl x0, x8, #2`.
    guard let lines = try await body("Cell.throughPointer") else { return }
    #expect(lines == ["mem64[arg0] = 5", "self.b = 1", "return ?"])
}

/// The indirect result is `noalias`: a store into it cannot change a field
/// of self, so fields read before the first store keep their names.
@Test func aStoreIntoTheResultBufferKeepsFieldReadsIfPresent() async throws {
    let path = "Fixtures/Sample/libMultiYield.O.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let text = functions.map { $0.renderStructured() }.joined(separator: "\n")
    #expect(text.contains("return MultiYield.Wide(a: self.a, b: self.c, c: self.d, d: self.e, e: self.a)"))
}

/// A pointer a call returned may point at the field as well:
/// `somePointer().pointee = 5` between the two loads.
@Test func aStoreThroughAReturnedPointerForgetsAnEarlierFieldReadIfPresent() async throws {
    guard let lines = try await body("Box.throughReturned") else { return }
    #expect(lines == ["let r0 = PointerStoreAlias.somePointer()", "mem64[r0] = 5", "return ?"])
}

/// Memory a call just allocated cannot be self, which was there before
/// the call: a coroutine's frame filled from self's fields keeps their
/// names. It read `mem64[r0 + 0x10] = x23; mem64[r0 + 0x18] = x8`.
@Test func aStoreIntoAFreshAllocationKeepsFieldReadsIfPresent() async throws {
    for (image, expected) in [
        ("libMultiYield.O.dylib", "mem64[r0 + 0x10] = self.d; mem64[r0 + 0x18] = self.e"),
        ("libF6Classes.O.dylib", "swift_unownedRetainStrong(self.back)\n    mem64[r0 + 0x18] = x0"),
    ] {
        let path = "Fixtures/Sample/\(image)"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
        let text = functions.map { $0.renderStructured() }.joined(separator: "\n")
        #expect(text.contains(expected), "\(image)")
    }
}
