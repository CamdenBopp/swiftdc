import Foundation
import MachOKit

/// The memory a whole-image run may plan to use.
///
/// The plain listing, `--cfg`, `--json` and `analyze` hold every decoded
/// instruction of the image at once. A 7M-instruction debug app would need
/// more than 10 GB that way, and a run that large has taken this host down.
/// Such a run is refused before it decodes anything, with an error that
/// names what does fit: the streamed pseudocode views, or a filter.
///
/// The estimate is linear in the image's instruction count. Measured with a
/// release build on 2026-12-27 (`/usr/bin/time -l`, peak footprint):
///
///     libSwiftParserDiagnostics   76,838 instructions   listing 148 MB   JSON   198 MB
///     libSwiftParser             235,376                        307 MB          464 MB
///     libSwiftSyntax             665,462                        971 MB        1,419 MB
///
/// which is about 1.4 KB an instruction for the listing and 2.1 KB for
/// JSON over a fixed 40 MB. The constants below round each up.
public struct MemoryBudget: Sendable, Equatable {
    /// The default, in megabytes: half of what a guard on this project's
    /// 16 GB host kills at.
    public static let defaultMegabytes = 4096
    public static let environmentKey = "SWIFTDC_MEMORY_BUDGET_MB"

    static let fixedBytes: UInt64 = 64 << 20
    static let listingBytesPerInstruction: UInt64 = 1536
    static let jsonBytesPerInstruction: UInt64 = 2304

    /// Megabytes; 0 means no limit.
    public let megabytes: Int

    public init(megabytes: Int) { self.megabytes = megabytes }

    /// A value that is not a whole number of megabytes from 0 up: a
    /// mistyped budget is an error, never the default.
    public struct Invalid: Error, CustomStringConvertible, Equatable {
        public let source: String
        public let value: String
        public var description: String {
            "\(source) must be a whole number of megabytes, 0 for no limit: got '\(value)'"
        }
    }

    /// The budget in force: the command's own option, else the environment,
    /// else the default.
    public static func resolve(option: Int?, environment: [String: String]) throws -> MemoryBudget {
        if let option {
            guard option >= 0 else { throw Invalid(source: "--memory-budget", value: String(option)) }
            return MemoryBudget(megabytes: option)
        }
        guard let text = environment[environmentKey] else { return MemoryBudget(megabytes: defaultMegabytes) }
        guard let value = Int(text), value >= 0 else { throw Invalid(source: environmentKey, value: text) }
        return MemoryBudget(megabytes: value)
    }

    /// What holding `instructions` decoded instructions is expected to cost.
    public static func estimatedBytes(instructions: UInt64, json: Bool) -> UInt64 {
        let each = json ? jsonBytesPerInstruction : listingBytesPerInstruction
        let (product, overflow) = instructions.multipliedReportingOverflow(by: each)
        let (sum, carried) = product.addingReportingOverflow(fixedBytes)
        return overflow || carried ? .max : sum
    }

    public struct Exceeded: Error, CustomStringConvertible, Equatable {
        public let instructions: UInt64
        public let estimatedMegabytes: UInt64
        public let budgetMegabytes: Int
        public var description: String {
            """
            this image has about \(instructions) instructions, and this output holds them all at once: \
            about \(estimatedMegabytes) MB, over the memory budget of \(budgetMegabytes) MB. \
            `disasm --pseudo` and `disasm --structured` stream and stay small; `--function <name>` \
            decodes only what it matches. To run this anyway, raise the budget with \
            --memory-budget <MB> or \(MemoryBudget.environmentKey) (0 for no limit).
            """
        }
    }

    /// Throws when a run that holds `instructions` at once is expected to
    /// pass the budget.
    public func requireFits(instructions: UInt64, json: Bool) throws {
        guard megabytes > 0 else { return }
        let estimate = Self.estimatedBytes(instructions: instructions, json: json)
        guard estimate > UInt64(megabytes) << 20 else { return }
        throw Exceeded(instructions: instructions, estimatedMegabytes: estimate >> 20, budgetMegabytes: megabytes)
    }
}

extension Disassembler {
    /// How many instructions the image's code sections hold: four bytes
    /// each on arm64. Zero for an image this does not decode.
    public func instructionCount(of machO: MachOFile) -> UInt64 {
        codeSections(in: machO).reduce(0) { $0 + UInt64($1.range.count) / 4 }
    }
}
