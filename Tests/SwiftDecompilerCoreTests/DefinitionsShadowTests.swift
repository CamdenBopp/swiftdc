import Foundation
import Testing
@testable import SwiftDecompilerCore

private typealias Location = Definitions.Location

/// What the table says a register read at `index` is, with copies
/// followed and joins opened: each leaf is a location and a non-join
/// definition.
private func origins(_ location: Location, before index: Int, in definitions: Definitions) -> Set<String>? {
    guard let first = definitions.reaching(location, before: index) else { return nil }
    var result = Set<String>(), seen = Set<String>()
    var work = [(location, first)]
    while let (place, definition) = work.popLast() {
        let root = definitions.root(place, definition)
        switch root.definition {
        case .entry: result.insert("entry \(root.location)")
        case .call(let at): result.insert("call \(at) \(root.location)")
        case .write(let at): result.insert("write \(at)")
        case .join(let block):
            if seen.insert("\(block) \(root.location)").inserted {
                work.append(contentsOf: definitions.inputs(ofJoinAt: block, root.location).map { (root.location, $0) })
            }
        }
    }
    return result
}

/// The tracer and the table are built apart and must tell one story.
/// Where the tracer says a register at a call or a return holds exactly
/// a call's result, the table must trace that register back, through
/// whole-register moves and joins, to that call's x0; where it says an
/// incoming argument, to the entry's value of that argument register.
/// A value that went through memory or a computing instruction is
/// outside what the table follows and is counted, not judged.
/// (2026-12-14, every fixture with `SWIFTDC_DEFINITIONS_ALL=1`: 65,691
/// functions, 26,787 agree, 366 of them an object handed through a
/// call, 1,237 through a load, none disagree.)
@Test func definitionsAgreeWithTheTracerOnTheFixturesIfPresent() async throws {
    let directory = "Fixtures/Sample"
    let images = ((try? FileManager.default.contentsOfDirectory(atPath: directory)) ?? [])
        .filter { $0.hasSuffix(".dylib") }.sorted()
    guard !images.isEmpty else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "no fixtures")
        return
    }
    let step = ProcessInfo.processInfo.environment["SWIFTDC_DEFINITIONS_ALL"] == nil ? 20 : 1
    var agreed = 0, throughWrites = 0, functions = 0, handedThrough = 0
    var disagreements: [String] = []
    var writers: [String: Int] = [:]
    for image in stride(from: 7, to: images.count, by: step).map({ images[$0] }) {
        let all = try await withStableDependencies {
            try await Disassembler(preset: .default).disassemble(path: "\(directory)/\(image)")
        }
        for function in all where function.instructions.count <= 4_000 {
            let cfg = FunctionCFG(function)
            let definitions = Definitions(
                function, cfg: cfg,
                callDefinitions: {
                    DisassembledFunction.calleeName(of: function.instructions[$0]) == "__chkstk_darwin"
                        ? Definitions.stackProbeDefinitions : nil
                },
                returnsFirstArgument: { Definitions.returnsItsArgument(function.instructions[$0]) })
            let analysis = ValueTracer().analyze(function)
            let indexOf = Dictionary(function.instructions.enumerated().map { ($1.address, $0) }, uniquingKeysWith: { a, _ in a })
            functions += 1
            func check(_ value: AbstractValue, register: Int, at address: UInt64) {
                guard let index = indexOf[address], let place = Location.general(register),
                      let found = origins(place, before: index, in: definitions) else { return }
                let expected: Set<String>
                switch value {
                case .callResult(let site):
                    guard let call = indexOf[site] else { return }
                    // The tracer names an object of unknown origin handed
                    // through `objc_retain` by that call; the table follows
                    // it to where it came from. Both are the same value.
                    if Definitions.returnsItsArgument(function.instructions[call]) {
                        guard let handed = origins(Location(index: 0), before: call, in: definitions) else { return }
                        expected = handed
                        handedThrough += 1
                    } else {
                        expected = ["call \(call) x0"]
                    }
                case .argument(let number) where number < 8:
                    expected = ["entry x\(number)"]
                default: return
                }
                if found == expected { agreed += 1; return }
                if found.contains(where: { $0.hasPrefix("write ") }) {
                    throughWrites += 1
                    for item in found where item.hasPrefix("write ") {
                        let at = Int(item.dropFirst(6)) ?? 0
                        let mnemonic = function.instructions[at].text.split(separator: " ").first.map(String.init) ?? "?"
                        writers[mnemonic, default: 0] += 1
                    }
                    return
                }
                if disagreements.count < 40 {
                    disagreements.append("\(image) \(function.symbol) 0x\(String(address, radix: 16)) x\(register): tracer \(value), table \(found.sorted())")
                }
            }
            for (address, site) in analysis.callSites.sorted(by: { $0.key < $1.key }) {
                for (register, value) in site.arguments.enumerated() { check(value, register: register, at: address) }
            }
            for (address, value) in analysis.exitValues.sorted(by: { $0.key < $1.key }) { check(value, register: 0, at: address) }
        }
    }
    print("shadow: functions \(functions), agreed \(agreed) (\(handedThrough) handed through a call), through a write \(throughWrites), disagreements \(disagreements.count)")
    print("shadow writers: \(writers.sorted { $0.value > $1.value }.prefix(25).map { "\($0.key) \($0.value)" }.joined(separator: ", "))")
    for line in disagreements { print("shadow: \(line)") }
    #expect(disagreements.isEmpty)
    // Whatever the table cannot follow came out of memory.
    #expect(writers.keys.allSatisfy { $0.hasPrefix("ld") }, "\(writers.keys.sorted())")
    #expect(agreed > 400 && throughWrites > 10, "agreed \(agreed), through a write \(throughWrites)")
}
