import Foundation
import Testing
@testable import SwiftDecompilerCore

/// `swiftdc audit` totals what the flat view did with every call and
/// plain store of an image and lists the operations with no reason.
private let cli = URL(fileURLWithPath: ".build/debug/swiftdc")
private let escaped = "Fixtures/Sample/libEscapedStore.dylib"

private func runAudit(_ arguments: [String]) throws -> (status: Int32, stdout: String, stderr: String)? {
    guard FileManager.default.fileExists(atPath: cli.path) else { return nil }
    let process = Process(), out = Pipe(), err = Pipe()
    process.executableURL = cli
    process.arguments = ["audit"] + arguments
    process.standardOutput = out
    process.standardError = err
    try process.run()
    let (stdout, stderr) = Shell.drain(out, err)
    process.waitUntilExit()
    return (process.terminationStatus, String(decoding: stdout, as: UTF8.self), String(decoding: stderr, as: UTF8.self))
}

private func sampleReport() -> AuditReport {
    var report = AuditReport()
    report.analysed = 4
    report.functions = 3
    report.calls = ["rendered": 5, "hidden reference-count": 2, "folded exit": 2]
    report.stores = ["address": 3, "frame above-passed-address": 2]
    report.findings = [
        .init(address: 0x2010, function: "_b", operation: "store", reason: "frame above-passed-address"),
        .init(address: 0x1004, function: "_a", operation: "store", reason: "frame above-passed-address"),
    ].sorted()
    return report
}

@Test func theAuditTextGivesTotalsThenFindingsInAddressOrder() {
    // Counts fall, and equal counts go by name, so the text never depends
    // on dictionary order.
    #expect(sampleReport().text(path: "lib.dylib") == """
        audit lib.dylib
        functions 4, 3 with a call or a store
        calls 9
          5        rendered
          2        folded exit
          2        hidden reference-count
        stores 5
          3        address
          2        frame above-passed-address
        unexplained 2
          0x1004  store  frame above-passed-address  _a
          0x2010  store  frame above-passed-address  _b

        """)
    // A limit says how many it left out, and a nonsense one lists none.
    let limited = sampleReport().text(path: "lib.dylib", limit: 1)
    #expect(limited.hasSuffix("unexplained 2\n  0x1004  store  frame above-passed-address  _a\n  … 1 more\n"))
    #expect(sampleReport().text(path: "lib.dylib", limit: -3).hasSuffix("unexplained 2\n  … 2 more\n"))
    #expect(AuditReport().text(path: "x") == """
        audit x
        functions 0: the image has no code to audit
        calls 0
        stores 0
        unexplained 0

        """)
}

@Test func theAuditJSONHoldsEveryFinding() throws {
    struct Decoded: Decodable {
        struct Item: Decodable { let address: String, function: String, operation: String, reason: String }
        let analysed: Int, functions: Int, calls: [String: Int], stores: [String: Int], unexplained: Int, findings: [Item]
    }
    let text = try sampleReport().json()
    #expect(text.hasSuffix("}\n"))
    let decoded = try JSONDecoder().decode(Decoded.self, from: Data(text.utf8))
    #expect(decoded.analysed == 4 && decoded.functions == 3 && decoded.unexplained == 2)
    #expect(decoded.calls == ["rendered": 5, "hidden reference-count": 2, "folded exit": 2])
    #expect(decoded.stores == ["address": 3, "frame above-passed-address": 2])
    #expect(decoded.findings.map(\.address) == ["0x1004", "0x2010"])
    #expect(decoded.findings.map(\.function) == ["_a", "_b"])
    #expect(decoded.findings.allSatisfy { $0.operation == "store" && $0.reason == "frame above-passed-address" })
}

/// The streamed audit counts what the array path records, event for
/// event, and its findings are the stores with no explaining rule.
@Test func theAuditCountsWhatTheRenderRecordsIfPresent() async throws {
    for path in [escaped, "Fixtures/Sample/libSample.dylib"] {
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let machO = try BinaryLoader.loadMachO(path: path)
        let report = try await withStableDependencies { try await AuditReport.audit(machO: machO) }
        // The same events from the whole-image array path.
        // The analysis records the stores and the render records the calls.
        let recorder = ProbeRecorder(filter: ProbeFilter(events: [ProbeEvent.renderedCall.id, ProbeEvent.memoryWrite.id]))
        let functions = try await withStableDependencies {
            try await Probe.recording(recorder) {
                let functions = try await Disassembler(preset: .default).disassemble(path: path)
                for function in functions { _ = function.renderPseudo() }
                return functions
            }
        }
        var calls: [String: Int] = [:], stores: [String: Int] = [:], unexplained: [UInt64] = []
        for record in recorder.records {
            func label(_ key: String) -> String? { if case .label(let text)? = record[key] { text } else { nil } }
            let rule = label("rule").map { " \($0)" } ?? ""
            if record.event == .renderedCall {
                calls[try #require(label("disposition")) + rule, default: 0] += 1
            } else {
                let key = try #require(label("level")) + rule
                stores[key, default: 0] += 1
                if AuditReport.unexplainedStores.contains(key) { unexplained.append(try #require(record.address)) }
            }
        }
        #expect(report.analysed == functions.count, "\(path)")
        #expect(report.functions > 0 && report.functions <= report.analysed, "\(path)")
        #expect(report.calls == calls, "\(path)")
        #expect(report.stores == stores, "\(path)")
        #expect(report.findings.map(\.address) == unexplained.sorted(), "\(path)")
        #expect(report.findings.allSatisfy { $0.operation == "store" && AuditReport.unexplainedStores.contains($0.reason) })
        if path == escaped {
            #expect(report.calls == ["rendered": 8])
            // `terminate` passes a buffer's address and stores above it;
            // `fail_with` does too, before a call that never returns.
            // `build` and `relay` store at the address they pass.
            #expect(report.findings.map(\.function) == ["_terminate", "_build", "_relay", "_fail_with"])
            #expect(report.stores == ["frame entry-save": 5, "frame above-passed-address": 2,
                                      "frame at-passed-address": 2, "frame reloaded": 2,
                                      "frame unread": 1])
            #expect(report.findings.map(\.reason) == [
                "frame above-passed-address", "frame at-passed-address", "frame at-passed-address",
                "frame above-passed-address",
            ])
        }
    }
}

/// Only a label that explains nothing is a finding.
@Test func onlyAnUnexplainedStoreIsAFinding() {
    // `unread` is not one yet: it mixes dead stores with outgoing stack
    // arguments, and it is split before it is counted.
    #expect(AuditReport.unexplainedStores == ["frame at-passed-address", "frame above-passed-address",
                                              "frame unclassified", "unresolved", "unanalysed"])
}

@Test func theAuditCommandReportsAndFailsOnRequestIfPresent() throws {
    guard FileManager.default.fileExists(atPath: escaped), let plain = try runAudit([escaped]) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(escaped) or the CLI")
        return
    }
    #expect(plain.status == 0)
    #expect(plain.stdout.hasPrefix("audit \(escaped)\nfunctions "))
    #expect(plain.stdout.contains("\ncalls 8\n  8        rendered\n"))
    #expect(plain.stdout.contains("  store  frame above-passed-address  _"))
    // Findings fail the run only when asked to.
    let failing = try #require(try runAudit([escaped, "--fail-on-findings"]))
    #expect(failing.status == 1)
    #expect(failing.stdout == plain.stdout)
    let limited = try #require(try runAudit([escaped, "--limit", "0"]))
    #expect(limited.status == 0)
    #expect(limited.stdout.contains(" more\n") && !limited.stdout.contains("  store  "))
    let json = try #require(try runAudit([escaped, "--json"]))
    #expect(json.status == 0)
    let object = try #require(try JSONSerialization.jsonObject(with: Data(json.stdout.utf8)) as? [String: Any])
    #expect((object["calls"] as? [String: Int]) == ["rendered": 8])
    #expect((object["findings"] as? [[String: String]])?.isEmpty == false)
    // A file that is no Mach-O is an error, never an empty audit.
    let bad = try #require(try runAudit(["Package.swift"]))
    #expect(bad.status == 2)
    #expect(bad.stdout.isEmpty && bad.stderr.contains("Error:"))
}

/// An audit of nothing is believed only when the linker's function starts
/// say the image holds no function.
@Test func anEmptyAuditIsCheckedAgainstTheFunctionStarts() throws {
    try AuditReport.requireAnalysis(analysed: 0, knownStarts: 0)
    try AuditReport.requireAnalysis(analysed: 3, knownStarts: 3)
    try AuditReport.requireAnalysis(analysed: 1, knownStarts: 0)
    #expect(throws: AuditReport.AnalysedNothing(knownStarts: 6)) {
        try AuditReport.requireAnalysis(analysed: 0, knownStarts: 6)
    }
    #expect(AuditReport.AnalysedNothing(knownStarts: 6).description
        == "no function was analysed, though the image records 6 function starts; nothing was audited")
}

/// An image with no code audits to nothing and says so.
@Test func aCodeFreeImageAuditsToNothingIfPresent() async throws {
    let path = "Fixtures/Sample/inputshape_empty.shape"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let report = try await AuditReport.audit(machO: try BinaryLoader.loadMachO(path: path))
    #expect(report == AuditReport())
    #expect(report.text(path: path).contains("functions 0: the image has no code to audit"))
    // The same empty result is refused when the image records functions.
    let machO = try BinaryLoader.loadMachO(path: path)
    #expect(AuditReport.knownStarts(of: machO) == 0)
    await #expect(throws: AuditReport.AnalysedNothing(knownStarts: 5)) {
        try await AuditReport.audit(machO: machO, knownStarts: { _ in 5 })
    }
    if FileManager.default.fileExists(atPath: escaped) {
        #expect(AuditReport.knownStarts(of: try BinaryLoader.loadMachO(path: escaped)) == 6)
    }
}

/// An x86_64 image decodes to nothing here, and its function starts say
/// it holds functions: the audit fails instead of reporting it clean.
@Test func anImageThatDecodesToNothingFailsTheAuditIfPresent() async throws {
    let path = "Fixtures/Sample/inputshape_x86_64.shape"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let machO = try BinaryLoader.loadMachO(path: path)
    let starts = AuditReport.knownStarts(of: machO)
    #expect(starts > 0)
    await #expect(throws: AuditReport.AnalysedNothing(knownStarts: starts)) {
        try await AuditReport.audit(machO: machO)
    }
    // The command refuses the architecture before it audits.
    let run = try #require(try runAudit([path]))
    #expect(run.status == 2)
    #expect(run.stdout.isEmpty && run.stderr.contains("Error:"))
    // It names the cause, the architecture, and not its effect.
    #expect(run.stderr.contains("x86_64") && !run.stderr.contains("function starts"), "\(run.stderr)")
}
