import Foundation
import SwiftDecompilerCore

extension SwiftdcFunction {
    /// swiftdc's name and structured render for each function of the
    /// image at `path`. Unfiltered, it streams, so only the text stays
    /// resident. A name swiftdc only synthesized (`sub_…`) is nil.
    public static func analyze(_ path: String, matching filter: String? = nil) async throws -> [SwiftdcFunction] {
        func fact(_ f: DisassembledFunction) -> SwiftdcFunction {
            let real = f.demangledName ?? (f.symbol.hasPrefix("sub_") ? nil : f.symbol)
            return SwiftdcFunction(entry: f.startAddress, name: real, structured: f.renderStructured())
        }
        if let filter {
            return try await Disassembler().disassemble(path: path, functionFilter: filter).map(fact)
        }
        let machO = try BinaryLoader.load(path: path)
        return await Disassembler().disassembleStreaming(machO: machO, transform: fact)
    }
}
