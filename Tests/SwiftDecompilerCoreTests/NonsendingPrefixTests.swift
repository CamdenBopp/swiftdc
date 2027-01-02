import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint A05-b. `nonisolated(nonsending)` puts two isolation words before
/// an async function's formals, and the mangled name does not say so: an
/// async entry therefore seeded no general register, and
/// `order(_ a: Int, _ b: Int) async -> Int { a &* 10 &+ b }` was
/// `return ?`. The body proves the prefix when it reads a register past
/// the last one its formals could reach without it.
/// nonsendingprefix.swift states each function's registers and result.
private let nonsending = ["libNonsendingPrefix.dylib", "libNonsendingPrefix.opt.dylib", "libNonsendingPrefix.size.dylib"]
private let concurrent = ["libNonsendingPrefix.concurrent.dylib", "libNonsendingPrefix.concurrent.opt.dylib",
                          "libNonsendingPrefix.concurrent.size.dylib"]

/// Each function the lab reports for `name`, with the general argument
/// registers its entry seeded as formals (`x2=arg0`).
private func seededFormals(_ name: String, in image: String) async throws -> [(function: String, seeds: [String])]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let report = try await withStableDependencies {
        try await LabReport.report(path: path, function: "NonsendingPrefix.\(name)")
    }
    let lines = report.components(separatedBy: "\n")
    return lines.indices.compactMap { index in
        guard lines[index].hasPrefix("  entry"), index > 0 else { return nil }
        let seeds = lines[index].components(separatedBy: " ").filter { $0.wholeMatch(of: #/x[0-9]+=.*arg.*/#) != nil }
        return (lines[index - 1], seeds.sorted())
    }
}

private func body(_ name: String, in image: String) async throws -> String? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix("NonsendingPrefix.\(name)") }, "\(name) in \(image)")
    return function.renderStructured().components(separatedBy: "\n").dropFirst().dropLast()
        .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.hasPrefix("//") }.joined(separator: "\n")
}

@Test(arguments: nonsending)
func aBodyThatReadsPastItsFormalsSeedsThemAfterThePrefixIfPresent(image: String) async throws {
    let expected: [(name: String, seeds: [String])] = [
        ("order(", ["x2=arg0", "x3=arg1"]),
        ("one(", ["x2=arg0"]),
        // One read past the formals is the proof, whichever formal it is.
        ("unusedTail(", ["x2=arg0", "x3=arg1"]),
        ("unusedHead(", ["x2=arg0", "x3=arg1"]),
        ("six(", ["x2=arg0", "x3=arg1", "x4=arg2", "x5=arg3", "x6=arg4", "x7=arg5"]),
        // A class formal is one register.
        ("held(", ["x2=arg0", "x3=arg1"]),
        ("relay(", ["x2=arg0", "x3=arg1"]),
        // Optimized, nothing is read and nothing proven. -Onone spills
        // every formal, and that is two reads past x1.
        ("unusedBoth(", image == "libNonsendingPrefix.dylib" ? ["x2=arg0", "x3=arg1"] : []),
        // A float formal, a formal past x7, metadata in the same bank, an
        // indirect result, a throwing function and a method.
        ("mixed(", []), ("seven(", []), ("generic<", []), ("wide(", []), ("throwing(", []), ("Holder.add(", []),
    ]
    for (name, seeds) in expected {
        guard let functions = try await seededFormals(name, in: image) else { return }
        let entry = try #require(functions.first { !$0.function.contains("resume partial function") }, "\(name) in \(image)")
        #expect(entry.seeds == seeds, "\(image) \(entry.function)")
    }
    // The formals cross the suspension in the context: the entry has them,
    // and no resume funclet takes one in a register.
    let suspended = try #require(try await seededFormals("suspended(", in: image))
    #expect(suspended.count > 1, "\(image): \(suspended.map(\.function))")
    for function in suspended {
        let isResume = function.function.contains("resume partial function")
        #expect(function.seeds == (isResume ? [] : ["x2=arg0", "x3=arg1"]), "\(image) \(function.function)")
    }
}

/// The same source and the same symbols without the prefix: nothing reads
/// past the formals, so no body proves the prefix and none is seeded from
/// x2. Optimized, four entries hop to the generic executor before anything
/// else. Two of them read x0 only, which proves the prefix absent: their
/// formal is seeded from x0 (AsyncEntryHopTests). `held` and `relay` save
/// x0 and x1, as a nonsending function that hops back would, and seed
/// nothing (NonsendingHopTests).
@Test(arguments: concurrent)
func theConcurrentTwinProvesNoPrefixIfPresent(image: String) async throws {
    guard let functions = try await seededFormals("", in: image) else { return }
    let asyncEntries = functions.filter { $0.function.contains(" async ") }
    #expect(asyncEntries.count >= 15, "\(image): \(asyncEntries.count)")
    let hopFirst: [String: [String]] = image == "libNonsendingPrefix.concurrent.opt.dylib" ? [
        "throwing(": ["x0=arg0"], "Holder.add(": ["x0=arg0"],
    ] : [:]
    for function in asyncEntries {
        let isResume = function.function.contains("resume partial function")
        let expected = isResume ? nil : hopFirst.first { function.function.contains("NonsendingPrefix.\($0.key)") }?.value
        #expect(function.seeds == (expected ?? []), "\(image) \(function.function) \(function.seeds)")
    }
    // `return ?`, or at -Osize an outlined tail.
    let order = try #require(try await body("order(", in: image))
    #expect(!order.contains("arg"), "\(image): \(order)")
    #expect(try await body("unusedBoth(", in: image) == "return 23")
    // Declined, and pinned so a recovery has a test to flip. `held` and
    // `relay` seeded `x0=arg0 x1=arg1` and `relay` returned
    // `(NonsendingPrefix.plain(arg1, arg0) + 1)`, all true here. Their
    // entry, `stp x0, x1, [x22, #0x10]` before the hop, is also what a
    // nonsending function saving its isolation is, so nothing is named
    // until a chain-wide proof of no isolation prefix exists.
    guard image == "libNonsendingPrefix.concurrent.opt.dylib" else { return }
    for name in ["held(", "relay("] {
        let entry = try #require(asyncEntries.first {
            $0.function.contains("NonsendingPrefix.\(name)") && !$0.function.contains("resume partial function")
        }, "\(name)")
        #expect(entry.seeds == [], "\(entry.function) \(entry.seeds)")
    }
    let all = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: "Fixtures/Sample/\(image)")
    }
    let relay = all.filter { $0.displayName.contains("NonsendingPrefix.relay(") }
    try #require(relay.count == 2, "\(relay.map(\.displayName))")
    for text in [relay.map { $0.renderStructured() }, relay.map { $0.renderPseudo() }].map({ $0.joined(separator: "\n") }) {
        #expect(text.contains("return (NonsendingPrefix.plain(?, ?) + 1)"), Comment(rawValue: text))
    }
}

/// What the seeds are for: the result is the source's.
@Test func aProvenNonsendingBodyReturnsItsFormalsIfPresent() async throws {
    let results: [String: [String: String]] = [
        "libNonsendingPrefix.dylib": [
            "order(": "return ((10 * arg0) + arg1)", "one(": "return (arg0 + 7)",
            "unusedTail(": "return (arg0 - 5)", "unusedHead(": "return (arg1 ^ 9)",
            "six(": "return (((((arg0 + (2 * arg1)) + (3 * arg2)) + (4 * arg3)) + (5 * arg4)) + (6 * arg5))",
        ],
        "libNonsendingPrefix.opt.dylib": [
            "order(": "return (arg1 + (arg0 * 10))", "one(": "return (arg0 + 7)",
            "unusedTail(": "return (arg0 - 5)", "unusedHead(": "return (arg1 ^ 9)",
        ],
        // -Osize outlines the tail of the others.
        "libNonsendingPrefix.size.dylib": ["one(": "return (arg0 + 7)", "unusedHead(": "return (arg1 ^ 9)"],
    ]
    for (image, expected) in results.sorted(by: { $0.key < $1.key }) {
        for (name, text) in expected.sorted(by: { $0.key < $1.key }) {
            guard let rendered = try await body(name, in: image) else { return }
            #expect(rendered == text, "\(image) \(name)")
        }
        for name in ["seven(", "generic<", "Holder.add("] {
            let rendered = try #require(try await body(name, in: image))
            #expect(!rendered.contains("arg"), "\(image) \(name): \(rendered)")
        }
        #expect(try await body("unusedBoth(", in: image) == "return 23")
        // The float formal is in v0 under either ABI.
        let mixed = try #require(try await body("mixed(", in: image))
        #expect(!mixed.contains("arg0") && !mixed.contains("arg2"), "\(image): \(mixed)")
    }
}

/// The proof on its own: the signature, the ordinary convention and the
/// registers the body reads.
@Test func aNonsendingEntryNeedsAReadPastItsFormals() {
    let order = "_$s16NonsendingPrefix5orderyS2i_SitYaF"
    let two = MethodEntryConvention.swiftFunction(scalarArguments: ["x0": 0, "x1": 1])
    let shifted = MethodEntryConvention.swiftFunction(scalarArguments: ["x2": 0, "x3": 1])
    func entry(_ ordinary: MethodEntryConvention?, _ symbol: String, _ reads: RegisterSet) -> MethodEntryConvention? {
        Disassembler.nonsendingAsyncEntry(ordinary, symbol: symbol, provenArgumentReads: reads)
    }
    #expect(entry(two, order, [2, 3]) == shifted)
    #expect(entry(two, order, [0, 1, 2, 3]) == shifted)
    #expect(entry(two, order, [2]) == shifted)
    #expect(entry(two, order, [3]) == shifted)
    // Only the registers the formals have without a prefix, or none.
    #expect(entry(two, order, [0, 1]) == nil)
    #expect(entry(two, order, [1]) == nil)
    #expect(entry(two, order, []) == nil)
    // Past both ABIs: neither explains the read.
    #expect(entry(two, order, [2, 4]) == nil)
    // The formals are not one general register each in order.
    #expect(entry(.swiftFunction(scalarArguments: ["x0": 0, "v0": 1]), order, [2, 3]) == nil)
    #expect(entry(.swiftFunction(scalarArguments: ["x0": 0]), order, [2, 3]) == nil)
    #expect(entry(.swiftFunction(scalarArguments: ["x0": 0, "x1": 1], genericMetadata: ["x2": "A"]), order, [2, 3]) == nil)
    #expect(entry(.swiftInstance(scalarArguments: ["x0": 0, "x1": 1]), order, [2, 3]) == nil)
    #expect(entry(nil, order, [2, 3]) == nil)
    // Seven formals would put the last past x7.
    let seven = MethodEntryConvention.swiftFunction(scalarArguments:
        Dictionary(uniqueKeysWithValues: (0 ..< 7).map { ("x\($0)", $0) }))
    #expect(entry(seven, "_$s16NonsendingPrefix5sevenyS2i_S6itYaF", [2, 3, 4, 5, 6, 7]) == nil)
    let six = MethodEntryConvention.swiftFunction(scalarArguments:
        Dictionary(uniqueKeysWithValues: (0 ..< 6).map { ("x\($0)", $0) }))
    #expect(entry(six, "_$s16NonsendingPrefix3sixyS2i_S5itYaF", [7]) == .swiftFunction(scalarArguments:
        Dictionary(uniqueKeysWithValues: (0 ..< 6).map { ("x\($0 + 2)", $0) })))
    // No formal: nothing to place.
    #expect(entry(.swiftFunction(scalarArguments: [:]), "_$s11AsyncReturn8constantSiyYaF", [0, 1]) == nil)
}

@Test func onlyAPlainAsyncScalarFunctionIsCounted() {
    func count(_ symbol: String) -> Int? { Disassembler.plainAsyncScalarFormalCount(symbol: symbol) }
    #expect(count("_$s16NonsendingPrefix5orderyS2i_SitYaF") == 2)
    #expect(count("_$s16NonsendingPrefix3oneyS2iYaF") == 1)
    #expect(count("_$s16NonsendingPrefix3sixyS2i_S5itYaF") == 6)
    #expect(count("_$s11AsyncReturn8constantSiyYaF") == 0)
    // Not async, generic, an indirect result, throwing, a method.
    #expect(count("_$s16NonsendingPrefix5plainyS2i_SitF") == nil)
    #expect(count("_$s16NonsendingPrefix7genericyS2i_xtYalF") == nil)
    #expect(count("_$s16NonsendingPrefix4wideySi_S4itSiYaF") == nil)
    #expect(count("_$s16NonsendingPrefix8throwingyS2iYaKF") == nil)
    #expect(count("_$s16NonsendingPrefix6HolderC3addyS2iYaF") == nil)
    // A String result is two words, and no symbol at all.
    #expect(count("_$s11AsyncReturn4nameSSyYaF") == nil)
    #expect(count("_main") == nil)
}

/// Every way in reaches the same proof, including the per-function
/// analysis that groups no async funclets and so takes the entry's
/// convention as it stands.
@Test func everyPipelinePlacesAProvenNonsendingBodyIfPresent() async throws {
    let path = "Fixtures/Sample/libNonsendingPrefix.opt.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let image = try BinaryLoader.load(path: path)
    let listing = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let array = await withStableDependencies { await Disassembler().disassemble(machO: image) }
    let filtered = try await withStableDependencies {
        try await Disassembler().disassemble(path: path, functionFilter: "NonsendingPrefix.")
    }
    let streamed = await withStableDependencies { await Disassembler().disassembleStreaming(machO: image, transform: { $0 }) }
    let each = await withStableDependencies {
        await Disassembler().analyzeEachFunction(at: Set(array.map(\.startAddress)), in: image, transform: { $0 })
    }
    for (index, group) in [listing, array, filtered, streamed, Array(each.values)].enumerated() {
        // relay(a, b) calls plain(b, a) before it returns.
        let relay = try #require(group.first { $0.displayName.hasPrefix("NonsendingPrefix.relay(") }, "pipeline \(index)")
        for text in [relay.renderStructured(), relay.renderPseudo()] {
            #expect(text.contains("NonsendingPrefix.plain(arg1, arg0)"), "pipeline \(index): \(text)")
        }
        // The ungrouped analysis does not know an async return.
        guard index < 4 else { continue }
        let order = try #require(group.first { $0.displayName.hasPrefix("NonsendingPrefix.order(") }, "pipeline \(index)")
        #expect(order.renderStructured().contains("return (arg1 + (arg0 * 10))"), "pipeline \(index): \(order.renderStructured())")
    }
}
