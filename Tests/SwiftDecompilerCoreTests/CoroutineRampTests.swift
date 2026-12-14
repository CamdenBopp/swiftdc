import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A `yield_once` accessor's ramp ends in a `ret` that yields: x0 is the
/// resume funclet and x1 the value. Read as a return, `pick`'s `_read`
/// (-O) rendered `self.hits += 1; return`, saying the accessor had
/// finished where it hands out `a` or `b &* 7` and resumes later
/// (`coroutineramp.swift`, sprint #158).
@Test func aCoroutineRampsExitIsAYieldIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libCoroutineRamp.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else { return }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func function(_ name: String) throws -> DisassembledFunction {
            try #require(functions.first { $0.displayName == "CoroRamp.Pair.\(name) : Swift.Int" }, "\(name) \(level)")
        }
        func occurrences(_ needle: String, in text: String) -> Int { text.components(separatedBy: needle).count - 1 }

        let read = try function("pick.read")
        let structured = read.renderStructured(), pseudo = read.renderPseudo()
        #expect(occurrences("yield ?", in: structured) == 1 && !structured.contains("return"), "\(level): \(structured)")
        // At -Osize the ramp leaves through a tail branch to an outlined
        // epilogue: the flat view ends on that call, claiming neither.
        #expect(occurrences("yield ?", in: pseudo) == (level == "Osize" ? 0 : 1) && !pseudo.contains("return"),
                "\(level): \(pseudo)")
        if level != "Osize" {
            // At -Osize these two leave through a tail branch to an outlined
            // epilogue, which is still a call (issues.md).
            for name in ["pick.modify", "scaled.modify"] {
                let text = try function(name).renderStructured()
                #expect(occurrences("yield ?", in: text) == 1 && !text.contains("return"), "\(level) \(name): \(text)")
            }
        }
        // A yield the field map proves keeps its storage, and a getter
        // that returns still returns.
        let countFunction = try function("count.modify")
        let count = countFunction.renderStructured(), countListing = countFunction.render()
        #expect(count.contains("yield &self.count") && !count.contains("yield ?"), "\(level): \(count)")
        // One yield per exit: the listing's notes carry no second one.
        #expect(countListing.contains("yield &self.count") && !countListing.contains("yield ?"),
                "\(level): \(countListing)")
        let plain = try function("plain.getter").renderStructured()
        #expect(plain.contains("return") && !plain.contains("yield"), "\(level): \(plain)")
    }
}

/// Only the ramp of a coroutine accessor yields; its continuations and
/// ordinary accessors return.
@Test func onlyACoroutineAccessorsRampIsARamp() {
    func function(_ name: String) -> DisassembledFunction {
        DisassembledFunction(symbol: "_f", demangledName: name, startAddress: 0x1000, instructions: [], source: .symbol)
    }
    for name in ["M.T.v.read : Swift.Int", "M.T.v.modify : Swift.Int", "M.T.v.read2 : Swift.Int",
                 "M.T.v.modify2 : Swift.Int", "M.T.v.yielding_mutate : Swift.Int", "M.T.v.yielding_borrow : Swift.Int"] {
        #expect(Disassembler.isCoroutineRamp(function(name)), "\(name)")
    }
    for name in ["M.T.v.getter : Swift.Int", "M.T.v.setter : Swift.Int",
                 "M.T.v.modify : Swift.Int with unmangled suffix \".resume.0\"", "M.T.read() -> Swift.Int",
                 "M.T.v.yielding_mutate : Swift.Int with unmangled suffix \".resume.0\""] {
        #expect(!Disassembler.isCoroutineRamp(function(name)), "\(name)")
    }
}

/// In a stripped image the resume funclet has no name, so a ramp's `ret`
/// carried the exit `return // x0 = sub_a2c` beside its yield, and the
/// flat view read `return`: the accessor finished.
@Test func aStrippedRampsExitIsNoReturnIfPresent() async throws {
    let path = "Fixtures/Sample/libCoroAccessors.opt.stripped.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let ramps = functions.filter { $0.displayName.hasSuffix(".modify") || $0.displayName.hasSuffix(".read") }
    #expect(!ramps.isEmpty)
    for ramp in ramps {
        for text in [ramp.renderPseudo(), ramp.renderStructured(), ramp.render()] {
            #expect(!text.contains("return") && text.contains("yield"), "\(ramp.displayName): \(text)")
        }
    }
}
