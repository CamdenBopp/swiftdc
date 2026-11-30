import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint A01-a. A filtered run decoded only the functions its filter
/// selected, and gave the async chain analysis no others. A resume funclet
/// selected alone had no entry funclet to read its context stores from:
/// `(1) suspend resume partial function for AsyncChildSeed.hopped()`
/// rendered `return AsyncChildSeed.observe(?)`, where the whole image
/// renders `observe(7)`.
private let fixture = "Fixtures/Sample/libAsyncChildSeed.dylib"

@Test func aFuncletFilteredAloneReadsItsChainIfPresent() async throws {
    guard FileManager.default.fileExists(atPath: fixture) else { return }
    let whole = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: fixture) }
    let resume = "(1) suspend resume partial function for AsyncChildSeed.hopped() async -> Swift.Int"
    let entry = "AsyncChildSeed.hopped() async -> Swift.Int"
    let unfiltered = try #require(whole.first { $0.displayName == resume })
    #expect(unfiltered.renderStructured().contains("return AsyncChildSeed.observe(7)"))
    for filter in [resume, entry] {
        let filtered = try await withStableDependencies {
            try await Disassembler(preset: .default).disassemble(path: fixture, functionFilter: filter)
        }
        // The same render as the whole image's, in every view.
        for function in filtered {
            let twin = try #require(whole.first { $0.startAddress == function.startAddress })
            #expect(function.renderStructured() == twin.renderStructured(), "\(filter): \(function.displayName)")
            #expect(function.renderPseudo() == twin.renderPseudo(), "\(filter): \(function.displayName)")
        }
        // The chain's other funclets were read, not emitted: only what the
        // filter names comes back.
        #expect(filtered.allSatisfy { $0.displayName.contains("AsyncChildSeed.hopped()") }, "\(filter)")
        #expect(filtered.contains { $0.displayName == resume } || filter == entry)
    }
    let alone = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: fixture, functionFilter: "(1) suspend resume partial function for AsyncChildSeed.hopped()")
    }
    #expect(alone.count == 1)
    #expect(alone.first?.renderStructured().contains("return AsyncChildSeed.observe(7)") == true)
}

/// Which funclets a filtered run reads besides its own.
@Test func aFilteredRunReadsOnlyItsOwnChains() {
    let chains: [UInt64: [UInt64]] = [0x100: [0x100, 0x140, 0x180], 0x200: [0x240], 0x300: [0x300, 0x340]]
    #expect(Disassembler.asyncChainDependencies(chains: chains, selected: [0x140]) == [0x100, 0x180])
    #expect(Disassembler.asyncChainDependencies(chains: chains, selected: [0x100]) == [0x140, 0x180])
    // The entry is a member of its chain even where the list omits it.
    #expect(Disassembler.asyncChainDependencies(chains: chains, selected: [0x240]) == [0x200])
    #expect(Disassembler.asyncChainDependencies(chains: chains, selected: [0x200]) == [0x240])
    // No chain selected, a function in no chain, every member selected.
    #expect(Disassembler.asyncChainDependencies(chains: chains, selected: []).isEmpty)
    #expect(Disassembler.asyncChainDependencies(chains: chains, selected: [0x999]).isEmpty)
    #expect(Disassembler.asyncChainDependencies(chains: chains, selected: [0x300, 0x340]).isEmpty)
    #expect(Disassembler.asyncChainDependencies(chains: chains, selected: [0x140, 0x340]) == [0x100, 0x180, 0x300])
    // A funclet that did not decode is missing, not empty.
    let ret = Instruction(address: 0x140, text: "ret", annotation: nil, controlFlow: .return, branchTarget: nil, detail: nil)
    #expect(Disassembler.isDecodedFunclet([ret], at: 0x140))
    #expect(!Disassembler.isDecodedFunclet([], at: 0x140))
    #expect(!Disassembler.isDecodedFunclet([ret], at: 0x144))
}
