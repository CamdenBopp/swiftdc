import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint L08-d. A String is two lowered words, each placed on its own:
/// after seven Ints its first word is x7 and its second the first stack
/// word. Nothing placed it, so it and every formal after it were lost on
/// both sides of the call: `split(a, …, g, s, z)` returned `?`, and its
/// caller read `split(1, 2, 3, 4, 5, 6, 7, ?, ?)`. splitstring.swift
/// states what each function returns.
private let images = ["libSplitString.dylib", "libSplitString.opt.dylib"]

private func bodies(in image: String) async throws -> [String: String]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path)
    }
    var bodies: [String: String] = [:]
    for function in functions where function.displayName.hasPrefix("SplitString.") {
        let name = function.displayName.dropFirst("SplitString.".count).prefix { $0 != "(" }
        bodies[String(name)] = function.renderStructured()
    }
    return bodies
}

@Test(arguments: images)
func theFormalsAfterASplitStringAreNamedIfPresent(image: String) async throws {
    guard let bodies = try await bodies(in: image) else { return }
    let optimized = image.contains(".opt")
    // z is arg8 at [sp, #8], past the String's second word.
    let split = try #require(bodies["split"])
    #expect(split.contains(optimized ? "(arg8 + (arg8 << 1))" : "(3 * arg8)"), "\(split)")
    // Both words on the stack: z is arg9 at [sp, #16].
    let whole = try #require(bodies["whole"])
    #expect(whole.contains(optimized ? "(arg9 + (arg9 << 2))" : "(5 * arg9)"), "\(whole)")
    // i at [sp], the String after it: z is arg10 at [sp, #24].
    let deep = try #require(bodies["deep"])
    #expect(deep.contains(optimized ? "- arg8) - arg10) + (arg10 << 3))" : "(7 * arg10)) - arg8)"), "\(deep)")
    // A ninth Double at [sp]: the String's second word is [sp, #8], z [sp, #16].
    let after = try #require(bodies["afterSpilledDouble"])
    #expect(after.contains(optimized ? "(arg17 + (arg17 << 4))" : "(17 * arg17)"), "\(after)")
    // Placed before this sprint, and still.
    #expect(try #require(bodies["fits"]).contains(optimized ? "(arg7 + (arg7 << 3))" : "(9 * arg7)"))
    #expect(try #require(bodies["early"]).contains(optimized ? "(arg2 * 19)" : "(19 * arg2)"))
}

@Test(arguments: images)
func aCallPassesASplitStringAndWhatFollowsItIfPresent(image: String) async throws {
    guard let bodies = try await bodies(in: image) else { return }
    let literal = image.contains(".opt")
        ? "\"split\"" : "Swift.String.init(_builtinStringLiteral:utf8CodeUnitCount:isASCII:)(\"split\", 5, 1)"
    let call = try #require(bodies["callSplit"])
    #expect(call.contains("SplitString.split(1, 2, 3, 4, 5, 6, 7, \(literal), (arg0 + 40))"), "\(call)")
    // The caller's own String is opaque; the Int after it is placed.
    let pass = try #require(bodies["passSplit"])
    #expect(pass.contains("SplitString.split(arg1, 2, 3, 4, 5, 6, 7, ?, (arg1 - 41))"), "\(pass)")
    // A String wholly on the stack keeps its two words there.
    #expect(try #require(bodies["callWhole"]).contains(", (arg0 + 42))"))
    #expect(try #require(bodies["callDeep"]).contains(", (arg0 + 43))"))
    #expect(try #require(bodies["callFits"]).contains(", (arg0 + 44))"))
}

@Test(arguments: images)
func nothingElseAtTheEdgeIsPlacedIfPresent(image: String) async throws {
    guard let bodies = try await bodies(in: image) else { return }
    // A typed throw, and an Optional's payload and tag.
    #expect(!(try #require(bodies["splitTyped"])).contains("arg8"))
    #expect(!(try #require(bodies["optionalAtEdge"])).contains("arg8"))
    #expect(try #require(bodies["callOptional"]).contains("optionalAtEdge(1, 2, 3, 4, 5, 6, 7, ?, ?)"))
    #expect(try #require(bodies["callTyped"]).contains("splitTyped(1, 2, 3, 4, 5, 6, 7, ?, ?)"))
    // A method seeds its formals whole or not at all.
    let method = try #require(bodies["Holder.splitMethod"])
    #expect(!method.contains("arg8") && !method.contains("arg0"), "\(method)")
}

/// Past a parameter whose registers are unknown the integer count is no
/// longer a register number, so a String there is not split at x7.
@Test func aStringAfterAnUnplacedParameterIsNotSplit() throws {
    let ints = Array(repeating: "Swift.Int", count: 7).joined(separator: ", ")
    let layout: Disassembler.SwiftArgumentLayout = try #require(Disassembler.swiftCallArgumentLayout(
        callee: "M.after(Other.Unknown, \(ints), Swift.String, Swift.Int) -> Swift.Int",
        enumCaseIndex: EnumCaseIndex(), classTypeIndex: ClassTypeIndex()))
    #expect(layout.splitStackSizes.isEmpty)
    #expect(layout.slots.isEmpty && layout.stack.count == 10)
    let placed: Disassembler.SwiftArgumentLayout = try #require(Disassembler.swiftCallArgumentLayout(
        callee: "M.split(\(ints), Swift.String, Swift.Int) -> Swift.Int",
        enumCaseIndex: EnumCaseIndex(), classTypeIndex: ClassTypeIndex()))
    #expect(placed.splitStackSizes == [8] && placed.slots.count == 8 && placed.stack.count == 1)
}
