import ArgumentParser
import Foundation
import SwiftDecompilerCore

/// Accounts for every call and plain store of an image: what the flat
/// view rendered, folded or hid and by which rule, and the operations it
/// has no reason for.
struct AuditCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "audit",
        abstract: "Count what the render did with every call and store, and list the ones it cannot explain.")
    @Argument(help: "Mach-O binary.") var path: String
    @Option(help: "Architecture slice of a fat binary.") var arch: String?
    @Flag(help: "Print JSON with every finding.") var json = false
    @Option(help: "Findings to list in the text report.") var limit = 50
    @Flag(help: "Exit 1 when any operation is unexplained.") var failOnFindings = false

    func run() async throws {
        let report: AuditReport
        do {
            let machO = try BinaryLoader.loadMachO(path: path, architecture: arch)
            try Disassembler.requireDecodableCode(machO)
            report = try await AuditReport.audit(machO: machO)
            print(json ? try report.json() : report.text(path: path, limit: limit), terminator: "")
        } catch {
            FileHandle.standardError.write(Data("Error: \(error)\n".utf8))
            throw ExitCode(2)
        }
        if failOnFindings, !report.findings.isEmpty { throw ExitCode(1) }
    }
}
