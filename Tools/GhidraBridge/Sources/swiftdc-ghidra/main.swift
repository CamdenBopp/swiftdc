// swiftdc-ghidra: open a binary in Ghidra from Swift, run auto-analysis,
// write swiftdc's facts into it, and print Ghidra's decompiled C. Ghidra
// runs in this process, in a JVM started through swift-java.
import ArgumentParser
import Foundation
import GhidraKit
import SwiftDecompilerCore
import SwiftJava
import SwiftJavaJNICore

@main
struct GhidraBridgeCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "swiftdc-ghidra",
        abstract: "Decompile a binary with Ghidra, annotated with swiftdc's analysis."
    )

    @Argument(help: "The Mach-O to import.")
    var binary: String

    @Option(name: .long, help: "Ghidra's install directory (the one holding `Ghidra/`).")
    var ghidra: String = GhidraBridgeCommand.defaultGhidraHome()

    @Option(name: [.short, .long], help: "Only functions whose name contains this.")
    var function: String?

    @Option(name: .long, help: "Seconds the decompiler may spend on one function.")
    var timeout: Int32 = 60

    @Flag(name: .long, help: "Leave Ghidra's output as it is; skip swiftdc's analysis.")
    var plain = false

    @Option(name: .long, help: "Keep the Ghidra project in this directory and save the program there.")
    var project: String?

    @Flag(name: .long, help: "Write the facts and save, but print no C.")
    var quiet = false

    @Flag(name: .long, help: "Decompile the program saved earlier in --project, as saved: no import, analysis or new facts.")
    var reopen = false

    static func defaultGhidraHome() -> String {
        if let home = ProcessInfo.processInfo.environment["GHIDRA_INSTALL_DIR"] { return home }
        return "/opt/homebrew/opt/ghidra/libexec"
    }

    func run() async throws {
        let utility = "\(ghidra)/Ghidra/Framework/Utility/lib/Utility.jar"
        guard FileManager.default.fileExists(atPath: utility) else {
            throw ValidationError("No Ghidra at \(ghidra): \(utility) is missing. Pass --ghidra or set GHIDRA_INSTALL_DIR.")
        }
        if reopen {
            guard project != nil else { throw ValidationError("--reopen needs --project.") }
            return try runGhidra(utility: utility, facts: [])
        }
        guard FileManager.default.fileExists(atPath: binary) else {
            throw ValidationError("No file at \(binary).")
        }
        let facts = plain ? [] : try await swiftdcFacts()
        // Everything after this point is synchronous: a JNI environment
        // belongs to one thread, and an await could resume on another.
        try runGhidra(utility: utility, facts: facts)
    }

    /// swiftdc's name and structured render for each function, streamed so
    /// only the text stays resident.
    func swiftdcFacts() async throws -> [SwiftdcFunction] {
        func fact(_ f: DisassembledFunction) -> SwiftdcFunction {
            let real = f.demangledName ?? (f.symbol.hasPrefix("sub_") ? nil : f.symbol)
            return SwiftdcFunction(entry: f.startAddress, name: real, structured: f.renderStructured())
        }
        if let function {
            return try await Disassembler().disassemble(path: binary, functionFilter: function).map(fact)
        }
        let machO = try BinaryLoader.load(path: binary)
        return await Disassembler().disassembleStreaming(machO: machO, transform: fact)
    }

    func runGhidra(utility: String, facts: [SwiftdcFunction]) throws {
        let jvm = try JavaVirtualMachine.shared(
            classpath: [utility],
            vmOptions: [
                "-Djava.system.class.loader=ghidra.GhidraClassLoader",
                "-Djava.awt.headless=true",
                "-Xmx4G",
            ]
        )
        let session = try GhidraSession(environment: try jvm.environment(), projectDirectory: project,
                                        reopen: reopen)
        defer { session.close() }
        if reopen {
            let program = try session.openSaved(URL(fileURLWithPath: binary).lastPathComponent)
            return try decompile(program, in: session)
        }
        let program = try session.open(binary)
        if !plain {
            let counts = try session.annotate(program, with: facts)
            FileHandle.standardError.write(Data("swiftdc-ghidra: \(counts)\n".utf8))
        }
        if project != nil { try session.save(program) }
        if quiet { return }
        try decompile(program, in: session)
    }

    func decompile(_ program: Program, in session: GhidraSession) throws {
        try session.decompile(program, matching: function, timeout: timeout) { name, entry, c in
            print("// \(name) @ 0x\(String(entry, radix: 16))")
            print(c)
        }
    }
}
