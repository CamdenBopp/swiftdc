import Foundation
import SwiftJava
import SwiftJavaJNICore

/// What swiftdc concluded about one function, keyed by its entry address.
public struct SwiftdcFunction: Sendable {
    public let entry: UInt64
    /// swiftdc's display name, or nil when it only synthesized `sub_…`.
    public let name: String?
    /// swiftdc's structured render.
    public let structured: String

    public init(entry: UInt64, name: String?, structured: String) {
        self.entry = entry
        self.name = name
        self.structured = structured
    }
}

public struct AnnotationCounts: Sendable, CustomStringConvertible {
    public var commented = 0
    public var renamed = 0
    /// swiftdc functions Ghidra has no function at.
    public var unmatched = 0
    /// Ghidra functions swiftdc has no function at.
    public var ghidraOnly = 0

    public var description: String {
        "commented \(commented), renamed \(renamed), swiftdc-only \(unmatched), Ghidra-only \(ghidraOnly)"
    }
}

extension GhidraSession {
    /// Writes swiftdc's facts into the program, in one transaction:
    ///
    /// - each matched function's plate comment becomes swiftdc's structured
    ///   render, which Ghidra's decompiler prints above its C;
    /// - a function whose name Ghidra made up (symbol source DEFAULT:
    ///   `FUN_…`, or a thunk shown under its target's name) takes swiftdc's
    ///   name, marked IMPORTED, when swiftdc has a real one.
    ///
    /// Functions are matched only by identical entry address. A name Ghidra
    /// took from a symbol or its own analysis is never replaced.
    public func annotate(_ program: Program, with facts: [SwiftdcFunction]) throws -> AnnotationCounts {
        var byEntry: [UInt64: Function] = [:]
        for function in try functions(of: program) {
            byEntry[UInt64(bitPattern: function.getEntryPoint().getOffset())] = function
        }
        let sources = try JavaClass<SourceType>(environment: environment)
        let imported = sources.IMPORTED, unnamed = sources.DEFAULT
        var counts = AnnotationCounts()
        var seen = Set<UInt64>()
        try transaction(program, "swiftdc facts") {
            for fact in facts.sorted(by: { $0.entry < $1.entry }) {
                guard let function = byEntry[fact.entry] else { counts.unmatched += 1; continue }
                seen.insert(fact.entry)
                function.setComment("swiftdc:\n" + fact.structured)
                counts.commented += 1
                if let name = fact.name, function.getSymbol().getSource().equals(unnamed) {
                    try function.setName(Self.ghidraSafe(name), imported)
                    counts.renamed += 1
                }
            }
        }
        counts.ghidraOnly = byEntry.keys.filter { !seen.contains($0) }.count
        return counts
    }

    /// Ghidra rejects spaces and some punctuation in a symbol name; a
    /// demangled Swift signature has both. Keep the readable shape and
    /// replace only what Ghidra refuses.
    static func ghidraSafe(_ name: String) -> String {
        String(name.map { $0 == " " ? "_" : $0 })
    }
}
