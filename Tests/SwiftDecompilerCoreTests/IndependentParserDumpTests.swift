import Foundation
import MachOKit
import Testing
@testable import SwiftDecompilerCore

/// Writes what this parser reads of each listed image (segments, symbols,
/// binds, rebases, and where sampled addresses lie in the file) for
/// `Tools/lief-check.py` to compare with LIEF's reading. Opt-in:
/// `SWIFTDC_PARSER_DUMP=<out dir>` and `SWIFTDC_PARSER_INPUTS=<list file>`.
@Test func dumpWhatTheParserReadsForAnIndependentCheck() throws {
    let environment = ProcessInfo.processInfo.environment
    guard let out = environment["SWIFTDC_PARSER_DUMP"], let list = environment["SWIFTDC_PARSER_INPUTS"] else { return }
    try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
    let inputs = try String(contentsOfFile: list, encoding: .utf8).split(separator: "\n").map(String.init)
    for (index, path) in inputs.enumerated() {
        guard let machO = try? BinaryLoader.load(path: path) else { continue }
        var document: [String: Any] = ["path": path]
        document["segments"] = machO.segments.map { segment in
            [segment.segmentName, segment.virtualMemoryAddress, segment.virtualMemorySize,
             segment.fileOffset, segment.fileSize] as [Any]
        }
        document["symbols"] = machO.symbols.map { [$0.name, $0.offset] as [Any] }
        let table = Disassembler.ChainedFixupTable()
        document["binds"] = table.allBinds(in: machO).map { [$0.key, $0.value] as [Any] }
        document["rebases"] = table.allRebases(in: machO).map { [$0.key, $0.value] as [Any] }
        var places: [[Any]] = []
        for segment in machO.segments {
            let start = UInt64(segment.virtualMemoryAddress), size = UInt64(segment.virtualMemorySize)
            for address in [start, start + size / 2, start + size - (size > 0 ? 1 : 0), start + UInt64(segment.fileSize)]
            where size > 0 {
                if case .file(let offset, _) = machO.segmentMap.location(ofAddress: address) {
                    places.append([address, offset])
                } else {
                    places.append([address, -1])
                }
            }
        }
        document["places"] = places
        let data = try JSONSerialization.data(withJSONObject: document, options: [.sortedKeys])
        try data.write(to: URL(fileURLWithPath: out).appendingPathComponent("\(index).json"))
    }
}
