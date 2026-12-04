import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint F03-d. A call's result stored to memory was spelled by its
/// register: `out.pointee = c.me()` rendered `Node.me(self: arg0)` and
/// `mem64[arg1] = x8`, the store saying nothing of where its value came
/// from. The call is now bound where it runs and the store names it.
/// storedresult.swift states what each function stores.
private let images = ["libStoredResult.dylib", "libStoredResult.opt.dylib", "libStoredResult.size.dylib"]

private func bodies(in image: String) async throws -> ((String) throws -> [String])? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    return { name in
        let function = try #require(functions.first { $0.displayName.hasPrefix("StoredResult.\(name)(") || $0.displayName.hasPrefix("\(name)(") }, "\(name) in \(image)")
        return function.renderStructured().components(separatedBy: "\n").dropFirst().dropLast()
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.hasPrefix("//") && !$0.isEmpty }
    }
}

@Test(arguments: images)
func aStoredCallResultIsBoundAndNamedAtItsStoreIfPresent(image: String) async throws {
    guard let body = try await bodies(in: image) else { return }
    let unoptimized = image == "libStoredResult.dylib"
    #expect(try body("keepPlain") == ["let r0 = StoredResult.plain(arg0)", "mem64[arg1] = r0"])
    // One result, two stores: one call.
    #expect(try body("keepTwice") == ["let r0 = StoredResult.plain(arg0)", "mem64[arg1] = r0", "mem64[arg2] = r0"])
    // A call between the result and its store.
    #expect(try body("keepLater") == ["let r0 = StoredResult.plain(arg0)", "StoredResult.note(7)", "mem64[arg1] = r0"])
    #expect(try body("keepScaled") == ["let r0 = StoredResult.plain(arg0)",
        unoptimized ? "mem64[arg1] = ((5 * r0) + 1)" : "mem64[arg1] = ((r0 + (r0 << 2)) + 1)"])
    // Two results, each its own call's.
    #expect(try body("keepBoth") == ["let r0 = StoredResult.plain(arg0)", "let r1 = StoredResult.plain(arg1)",
                                     "mem64[arg2] = (r0 - r1)"])
    // No call, no binding.
    #expect(try body("keepFormal") == ["mem64[arg1] = (arg0 + 9)"])
    // A method's result is its own, whichever instance it turns out to be.
    let other = try body("keepOther")
    #expect(other.count == 2 && other[0].hasPrefix("let r0 = ") && other[0].contains("Node.other(")
        && other[1] == "mem64[arg1] = r0", "\(image): \(other)")
    if unoptimized {
        #expect(try body("keepMe") == ["let r0 = StoredResult.Node.me(self: arg0)", "mem64[arg1] = r0"])
    } else {
        // Optimized, the machine stores the receiver: the callee is `mov
        // x0, x20; ret`, or the store reads x20 itself.
        #expect(try body("keepMe").last == "mem64[arg1] = arg0")
    }
    // A result stored into a result buffer was already bound.
    if !unoptimized {
        #expect(try body("keepWide") == ["let r0 = StoredResult.plain(arg0)",
                                         "return StoredResult.Big(a: r0, b: 1, c: 2, d: 3, e: 4)"])
    }
    // A store into self names its field. Where nothing runs between the
    // call and the store it spells the call in place, and is not bound;
    // where the exclusivity check does, it was bound already.
    #expect(try body("Tally.recount") == ["self.count = StoredResult.plain(arg0)"])
    #expect(try body("Node.remember") == ["let r0 = StoredResult.plain(arg0)", "self.n = r0"])
    // A store names a bound result as its value, never as its address:
    // an object's own fields are still written through its register.
    if !unoptimized {
        // -O allocates in a specialization, -Osize in the method itself.
        let made = try body(image == "libStoredResult.opt.dylib"
            ? "function signature specialization <Arg[0] = Dead> of StoredResult.Node.other" : "Node.other")
        #expect(made.contains("mem64[x0 + 0x10] = 0"), "\(image): \(made)")
    }
    // A metadata accessor is no call a reader sees: nothing is bound, and
    // with no statement showing what wrote x0 its register names nothing
    // either, so the store declines.
    #expect(try body("keepType") == ["mem64[arg0] = ?"])
    // Never a bare register on the right of a store.
    for name in ["keepMe", "keepOther", "keepPlain", "keepTwice", "keepLater", "keepScaled", "keepBoth", "keepFormal"] {
        for line in try body(name) {
            #expect(line.wholeMatch(of: #/.* = [xw][0-9]+/#) == nil, "\(image) \(name): \(line)")
        }
    }
}
