import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Q14 of docs/STABLE-1.0.md: a run that holds every instruction of an
/// image at once, and is expected to pass the memory budget, is refused
/// before it decodes anything, by an error that names what does fit.

@Test func anEstimateIsLinearInTheInstructionCount() {
    // 1.5 KB an instruction for the listing, 2.25 KB for JSON, over 64 MB.
    #expect(MemoryBudget.estimatedBytes(instructions: 0, json: false) == 64 << 20)
    #expect(MemoryBudget.estimatedBytes(instructions: 1000, json: false) == (64 << 20) + 1_536_000)
    #expect(MemoryBudget.estimatedBytes(instructions: 1000, json: true) == (64 << 20) + 2_304_000)
    // The three measured images (MemoryBudget's comment) stay under it.
    for (instructions, listing, json) in [(76_838, 148, 198), (235_376, 307, 464), (665_462, 971, 1419)] as [(UInt64, UInt64, UInt64)] {
        #expect(MemoryBudget.estimatedBytes(instructions: instructions, json: false) >> 20 >= listing)
        #expect(MemoryBudget.estimatedBytes(instructions: instructions, json: true) >> 20 >= json)
    }
    // A count no machine holds is too large, not a small number.
    #expect(MemoryBudget.estimatedBytes(instructions: .max, json: false) == .max)
    #expect(MemoryBudget.estimatedBytes(instructions: .max / 1536, json: false) == .max)
}

@Test func aBudgetComesFromTheOptionThenTheEnvironmentThenTheDefault() throws {
    #expect(try MemoryBudget.resolve(option: nil, environment: [:]) == MemoryBudget(megabytes: 4096))
    #expect(try MemoryBudget.resolve(option: nil, environment: ["SWIFTDC_MEMORY_BUDGET_MB": "512"]) == MemoryBudget(megabytes: 512))
    #expect(try MemoryBudget.resolve(option: 9, environment: ["SWIFTDC_MEMORY_BUDGET_MB": "512"]) == MemoryBudget(megabytes: 9))
    #expect(try MemoryBudget.resolve(option: 0, environment: [:]) == MemoryBudget(megabytes: 0))
    // A mistyped budget is an error, never the default.
    #expect(throws: MemoryBudget.Invalid(source: "SWIFTDC_MEMORY_BUDGET_MB", value: "4g")) {
        try MemoryBudget.resolve(option: nil, environment: ["SWIFTDC_MEMORY_BUDGET_MB": "4g"])
    }
    #expect(throws: MemoryBudget.Invalid(source: "SWIFTDC_MEMORY_BUDGET_MB", value: "-1")) {
        try MemoryBudget.resolve(option: nil, environment: ["SWIFTDC_MEMORY_BUDGET_MB": "-1"])
    }
    #expect(throws: MemoryBudget.Invalid(source: "--memory-budget", value: "-5")) {
        try MemoryBudget.resolve(option: -5, environment: [:])
    }
}

@Test func aRunOverTheBudgetIsRefusedAndOneAtItIsNot() throws {
    // 100 MB holds 64 MB fixed and 36 MB of instructions: 24,576 of them.
    let budget = MemoryBudget(megabytes: 100)
    try budget.requireFits(instructions: 24_576, json: false)
    #expect(throws: MemoryBudget.Exceeded(instructions: 24_577, estimatedMegabytes: 100, budgetMegabytes: 100)) {
        try budget.requireFits(instructions: 24_577, json: false)
    }
    // JSON costs more for the same image.
    #expect(throws: MemoryBudget.Exceeded.self) { try budget.requireFits(instructions: 24_576, json: true) }
    // Zero is no limit.
    try MemoryBudget(megabytes: 0).requireFits(instructions: .max, json: true)
    let message = MemoryBudget.Exceeded(instructions: 7_000_000, estimatedMegabytes: 10_317, budgetMegabytes: 4096).description
    for part in ["7000000 instructions", "10317 MB", "4096 MB", "--pseudo", "--structured", "--function", "--memory-budget", "SWIFTDC_MEMORY_BUDGET_MB"] {
        #expect(message.contains(part), "\(part): \(message)")
    }
}

/// The count is the image's own: its code bytes over four. Every
/// instruction the disassembler returns is one of them.
@Test func anImagesInstructionCountCoversWhatIsDecodedIfPresent() async throws {
    let path = "Fixtures/Sample/libSample.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let count = Disassembler().instructionCount(of: try BinaryLoader.load(path: path))
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let decoded = UInt64(functions.reduce(0) { $0 + $1.instructions.count })
    #expect(decoded > 0 && count >= decoded && count < decoded * 2, "\(count) against \(decoded) decoded")
}

/// Through the command line: the listing, --cfg, --json and analyze are
/// refused; the streamed views and a filtered run are not.
@Test func theCommandLineRefusesAWholeImageRunOverItsBudgetIfPresent() throws {
    let binary = URL(fileURLWithPath: ".build/debug/swiftdc")
    let path = "Fixtures/Sample/libSample.dylib"
    guard FileManager.default.fileExists(atPath: binary.path), FileManager.default.fileExists(atPath: path) else { return }
    func run(_ arguments: [String], budget: String?) throws -> (status: Int32, out: String, err: String) {
        let process = Process(), out = Pipe(), err = Pipe()
        process.executableURL = binary
        process.arguments = arguments
        var environment = ProcessInfo.processInfo.environment
        environment["SWIFTDC_MEMORY_BUDGET_MB"] = budget
        process.environment = environment
        process.standardOutput = out
        process.standardError = err
        try process.run()
        let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        let errors = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        return (process.terminationStatus, text, errors)
    }
    for arguments in [["disasm", path], ["disasm", path, "--cfg"], ["disasm", path, "--json"], ["analyze", path]] {
        let refused = try run(arguments, budget: "1")
        #expect(refused.status == 1 && refused.out.isEmpty, "\(arguments): \(refused.status)")
        #expect(refused.err.contains("over the memory budget of 1 MB") && refused.err.contains("--structured"),
                "\(arguments): \(refused.err)")
        // The same run fits the default, and the option outranks the environment.
        #expect(try run(arguments, budget: nil).status == 0, "\(arguments)")
        #expect(try run(arguments + ["--memory-budget", "0"], budget: "1").status == 0, "\(arguments)")
    }
    for arguments in [["disasm", path, "--pseudo"], ["disasm", path, "--structured"], ["disasm", path, "-f", "Point.x.getter"]] {
        let streamed = try run(arguments, budget: "1")
        #expect(streamed.status == 0 && streamed.out.contains("Sample.Point.x.getter"), "\(arguments): \(streamed.err)")
    }
    // An image of the dyld shared cache takes the same refusal on its own
    // path through each command. Skipped where this host has no such image.
    let image = ["--image-path", "/usr/lib/libxpc_datastores.dylib"]
    for arguments in [["disasm"] + image + ["--json"], ["analyze"] + image] where try run(arguments, budget: nil).status == 0 {
        let refused = try run(arguments, budget: "1")
        #expect(refused.status == 1 && refused.err.contains("over the memory budget of 1 MB"), "\(arguments): \(refused.err)")
    }
    let mistyped = try run(["disasm", path], budget: "lots")
    #expect(mistyped.status == 1 && mistyped.err.contains("SWIFTDC_MEMORY_BUDGET_MB must be a whole number"), "\(mistyped.err)")
}
