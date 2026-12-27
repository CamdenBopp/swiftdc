import Foundation
import MachOKit
import Synchronization

/// What the render did with every call and every plain store of an image,
/// and the ones it has no reason for.
///
/// It reads two probe events of an ordinary streamed run, `render.call`
/// and `render.memory-write`, so it reports what `disasm --pseudo`
/// decides. A probe run never changes the analysis
/// (`probeRecordingDoesNotChangeOutputIfPresent`). It proves accounting,
/// not equivalence: a store rendered with the wrong value is counted as
/// rendered.
public struct AuditReport: Sendable, Equatable {
    /// An operation with no statement and no rule that explains why.
    public struct Finding: Sendable, Equatable, Comparable {
        public let address: UInt64
        public let function: String
        /// `store` or `call`.
        public let operation: String
        public let reason: String

        public static func < (a: Finding, b: Finding) -> Bool {
            (a.address, a.operation, a.reason) < (b.address, b.operation, b.reason)
        }
    }

    /// Functions analysed and rendered.
    public var analysed = 0
    /// Those that recorded at least one call or store.
    public var functions = 0
    /// Calls by disposition, then rule: `rendered`, `hidden reference-count`.
    public var calls: [String: Int] = [:]
    /// Plain stores by level, then rule: `address`, `frame reloaded`.
    public var stores: [String: Int] = [:]
    public var findings: [Finding] = []

    public init() {}

    /// The store labels that are no explanation: nothing rendered and no
    /// rule that makes hiding it right.
    public static let unexplainedStores: Set<String> = [
        "frame at-passed-address", "frame above-passed-address", "frame unclassified", "unresolved", "unanalysed",
    ]

    /// The audit analysed nothing in an image the linker says has
    /// functions: a failure, never a clean report.
    public struct AnalysedNothing: Error, CustomStringConvertible, Equatable {
        public let knownStarts: Int
        public var description: String {
            "no function was analysed, though the image records \(knownStarts) function starts; nothing was audited"
        }
    }

    /// An empty audit is believed only when the image's own function
    /// starts agree that there is nothing to analyse.
    static func requireAnalysis(analysed: Int, knownStarts: Int) throws {
        if analysed == 0, knownStarts > 0 { throw AnalysedNothing(knownStarts: knownStarts) }
    }

    /// The function starts the image itself records, the audit's oracle.
    static func knownStarts(of machO: MachOFile) -> Int { Disassembler().functionStarts(of: machO).count }

    public static func audit(machO: MachOFile) async throws -> AuditReport {
        try await audit(machO: machO, knownStarts: knownStarts(of:))
    }

    static func audit(machO: MachOFile, knownStarts: (MachOFile) -> Int) async throws -> AuditReport {
        let collected = Mutex(Collected())
        let recorder = ProbeRecorder(
            filter: ProbeFilter(events: [ProbeEvent.renderedCall.id, ProbeEvent.memoryWrite.id]),
            output: .records { record in collected.withLock { $0.add(record) } })
        await Probe.recording(recorder) {
            let rendered: [Void] = await Disassembler().disassembleStreaming(machO: machO) { _ = $0.renderPseudo() }
            collected.withLock { $0.analysed = rendered.count }
        }
        let report = collected.withLock { $0.report() }
        try requireAnalysis(analysed: report.analysed, knownStarts: knownStarts(machO))
        return report
    }

    struct Collected: Sendable {
        var analysed = 0
        var functions = Set<UInt64>()
        var calls: [String: Int] = [:]
        var stores: [String: Int] = [:]
        var findings: [Finding] = []

        mutating func add(_ record: ProbeRecord) {
            func label(_ key: String) -> String? {
                if case .label(let text)? = record[key] { text } else { nil }
            }
            if let start = record.function?.start { functions.insert(start) }
            let rule = label("rule").map { " \($0)" } ?? ""
            switch record.event {
            case .renderedCall:
                calls[(label("disposition") ?? "?") + rule, default: 0] += 1
            case .memoryWrite:
                let key = (label("level") ?? "?") + rule
                stores[key, default: 0] += 1
                if AuditReport.unexplainedStores.contains(key), let address = record.address {
                    findings.append(Finding(address: address, function: record.function?.name ?? "?",
                                            operation: "store", reason: key))
                }
            default: break
            }
        }

        func report() -> AuditReport {
            var report = AuditReport()
            report.analysed = analysed
            report.functions = functions.count
            report.calls = calls
            report.stores = stores
            report.findings = findings.sorted()
            return report
        }
    }

    /// The report as text: the totals, then at most `limit` findings in
    /// address order.
    public func text(path: String, limit: Int = 50) -> String {
        func table(_ title: String, _ counts: [String: Int]) -> [String] {
            let total = counts.values.reduce(0, +)
            return ["\(title) \(total)"] + counts.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map {
                "  \(String($0.value).padding(toLength: 8, withPad: " ", startingAt: 0)) \($0.key)"
            }
        }
        var lines = ["audit \(path)", analysed == 0
            ? "functions 0: the image has no code to audit"
            : "functions \(analysed), \(functions) with a call or a store"]
        lines += table("calls", calls)
        lines += table("stores", stores)
        lines.append("unexplained \(findings.count)")
        for finding in findings.prefix(max(limit, 0)) {
            lines.append("  0x\(String(finding.address, radix: 16))  \(finding.operation)  \(finding.reason)  \(finding.function)")
        }
        if findings.count > max(limit, 0) { lines.append("  … \(findings.count - max(limit, 0)) more") }
        return lines.joined(separator: "\n") + "\n"
    }

    /// The report as JSON with sorted keys: every finding, no limit.
    public func json() throws -> String {
        struct Encoded: Encodable {
            struct Item: Encodable { let address: String, function: String, operation: String, reason: String }
            let schema = JSONSchema.audit.rawValue
            let analysed: Int, functions: Int, calls: [String: Int], stores: [String: Int], unexplained: Int, findings: [Item]
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let value = Encoded(analysed: analysed, functions: functions, calls: calls, stores: stores, unexplained: findings.count,
                            findings: findings.map {
                                .init(address: "0x" + String($0.address, radix: 16), function: $0.function,
                                      operation: $0.operation, reason: $0.reason)
                            })
        return String(decoding: try encoder.encode(value), as: UTF8.self) + "\n"
    }
}
