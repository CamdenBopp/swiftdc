import Testing
import Foundation
@testable import SwiftDecompilerCore

private let levels = ["libClassFulfill.dylib", "libClassFulfill.opt.dylib", "libClassFulfill.size.dylib"]

private func classFulfillFunctions(_ library: String) async throws -> [DisassembledFunction]? {
    let path = "Fixtures/Sample/\(library)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    return try await withStableDependencies { try await Disassembler().disassemble(path: path) }
}

/// A class formal built from a type parameter supplies that parameter's
/// metadata, and IRGen passes only the rest, in parameter order after the
/// formals. Any such formal used to decline every metadata argument, so
/// `afterCrate<A, B>(Crate<A>, B)` copied its result through an unnamed
/// `indirect_jump(?)`. classfulfill.swift states each function's registers.
@Test func aClassFormalLeavesTheOtherMetadataInOrderIfPresent() async throws {
    let expected: [(name: String, registers: [String: String])] = [
        ("afterCrate", ["x2": "B"]),
        // The source is the second formal: A is what is left.
        ("beforeCrate", ["x2": "A"]),
        // A class that may be a subclass.
        ("afterTrunk", ["x2": "B"]),
        // Both arguments of one class, and one inside a struct argument.
        ("afterDuo", ["x2": "C"]),
        ("afterSlipCrate", ["x2": "B"]),
        // A tuple argument leads to nothing: both are passed.
        ("afterTupleCrate", ["x2": "A", "x3": "B"]),
        ("afterTwoCrates", ["x3": "C"]),
        // An Objective-C class and one nested in a generic type: declined.
        ("afterCache", [:]),
        ("afterInner", [:]),
    ]
    for library in levels {
        let path = "Fixtures/Sample/\(library)"
        guard FileManager.default.fileExists(atPath: path) else { return }
        for (name, registers) in expected {
            // What the analysis seeded at entry, from its own record.
            let report = try await withStableDependencies {
                try await LabReport.report(path: path, function: "ClassFulfill.\(name)<")
            }
            let entry = try #require(report.components(separatedBy: "\n").first { $0.hasPrefix("  entry") })
            let seeded = entry.components(separatedBy: " ").filter { $0.contains("=generic-metadata(parameter:") }
                .map { String($0.prefix(2)) }
            #expect(seeded == registers.keys.sorted(), Comment(rawValue: "\(library) \(entry)"))
            for (register, parameter) in registers {
                #expect(entry.contains("\(register)=generic-metadata(parameter: \(parameter))"),
                        Comment(rawValue: "\(library) \(entry)"))
            }
            // Fewer metadata arguments than parameters places no table.
            #expect(!entry.contains("generic-witness-table"), Comment(rawValue: "\(library) \(entry)"))
        }
    }
}

/// What the registers name: the copy of the returned value goes through
/// the value witnesses of its own parameter. -Osize outlines the copy.
@Test func aResultCopyNamesTheParameterLeftAfterAClassFormalIfPresent() async throws {
    let named = ["afterCrate": "B", "beforeCrate": "A", "afterTrunk": "B", "afterDuo": "C",
                 "afterSlipCrate": "B", "afterTupleCrate": "B", "afterTwoCrates": "C"]
    for library in levels.dropLast() {
        guard let functions = try await classFulfillFunctions(library) else { return }
        for (name, parameter) in named.sorted(by: { $0.key < $1.key }) {
            let function = try #require(functions.first { $0.displayName.hasPrefix("ClassFulfill.\(name)<") })
            let text = function.renderStructured()
            #expect(text.contains("initializeWithCopy value witness for \(parameter)(&result, "),
                    Comment(rawValue: "\(library)\n\(text)"))
            #expect(text.components(separatedBy: " value witness for ").count == 2, Comment(rawValue: text))
        }
        for name in ["afterCache", "afterInner"] {
            let function = try #require(functions.first { $0.displayName.hasPrefix("ClassFulfill.\(name)<") })
            let text = function.renderStructured()
            #expect(!text.contains(" value witness for "), Comment(rawValue: "\(library)\n\(text)"))
        }
    }
}

/// The formals a signature reads a source from, by mangled name alone.
@Test func aSignaturesPassedMetadataSkipsWhatAClassSupplies() {
    // f<A, B>(Crate<A>, B) and f<A, B>(A, Crate<B>).
    #expect(Disassembler.passedGenericMetadata(symbol: "_$s12ClassFulfill10afterCrateyq_AA0D0CyxG_q_tr0_lF") == [1])
    #expect(Disassembler.passedGenericMetadata(symbol: "_$s12ClassFulfill11beforeCrateyxx_AA0D0Cyq_Gtr0_lF") == [0])
    // A struct argument is followed, a tuple argument is not.
    #expect(Disassembler.passedGenericMetadata(symbol: "_$s12ClassFulfill14afterSlipCrateyq_AA0E0CyAA0D0VyxGG_q_tr0_lF") == [1])
    #expect(Disassembler.passedGenericMetadata(symbol: "_$s12ClassFulfill15afterTupleCrateyq_AA0E0Cyx_SitG_q_tr0_lF") == [0, 1])
    // An Objective-C class and a class nested in a generic type.
    #expect(Disassembler.passedGenericMetadata(symbol: "_$s12ClassFulfill10afterCacheyq_So7NSCacheCyxxG_q_tRlzCr0_lF") == nil)
    #expect(Disassembler.passedGenericMetadata(symbol: "_$s12ClassFulfill10afterInneryq_AA5OuterO0D0Cyx_G_q_tr0_lF") == nil)
    // Not a generic function, and not a function.
    #expect(Disassembler.passedGenericMetadata(symbol: "_$s12ClassFulfill4noteyySiF") == nil)
    #expect(Disassembler.passedGenericMetadata(symbol: "_main") == nil)
}
