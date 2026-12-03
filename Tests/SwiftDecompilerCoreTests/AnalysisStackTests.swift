import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A function's analysis runs on a thread with a large stack. In a debug
/// build the value renderer takes 22 KB a frame and nests eight deep under
/// the enrichment, and a dispatch worker or a test's own thread has 512 KB:
/// twice a new case in the renderer overflowed it and killed the suite.

/// Recursion that needs far more than a default thread's stack.
private func depth(_ remaining: Int) -> Int {
    var pad = (0, 0, 0, 0, 0, 0, 0, 0)
    withUnsafeMutableBytes(of: &pad) { $0[0] = UInt8(truncatingIfNeeded: remaining) }
    return remaining == 0 ? Int(pad.0) : 1 + depth(remaining - 1)
}

@Test func workOnTheLargeStackHasRoomAndReturnsItsValue() {
    // About 8 MB of frames in a debug build, where a worker has 512 KB.
    #expect(Parallel.onLargeStack { depth(60_000) } == 60_000)
    #expect(Parallel.analysisStackSize >= 16 * 1024 * 1024)
}

@Test func workAlreadyOnTheLargeStackRunsInPlace() {
    #expect(!Parallel.isOnLargeStack)
    let threads = Parallel.onLargeStack { () -> [ObjectIdentifier] in
        #expect(Parallel.isOnLargeStack)
        let outer = ObjectIdentifier(Thread.current)
        let inner = Parallel.onLargeStack { ObjectIdentifier(Thread.current) }
        return [outer, inner]
    }
    #expect(threads.count == 2 && threads[0] == threads[1])
}

/// The analysis itself asks for that stack. `analyzeEachFunction` analyses
/// one function at a time with no batch around it, so each call starts a
/// thread of its own: one for every function asked for.
@Test func eachFunctionsAnalysisRunsOnTheLargeStackIfPresent() async throws {
    let path = "Fixtures/Sample/libCReturn.O2.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let image = try BinaryLoader.load(path: path)
    let functions = await withStableDependencies { await Disassembler().disassemble(machO: image) }
    let addresses = Set(functions.map(\.startAddress))
    try #require(addresses.count >= 4)
    let before = Parallel.largeStackThreadsStarted.load(ordering: .relaxed)
    let each = await withStableDependencies {
        await Disassembler().analyzeEachFunction(at: addresses, in: image, transform: { $0.startAddress })
    }
    #expect(each.count == addresses.count)
    #expect(Parallel.largeStackThreadsStarted.load(ordering: .relaxed) - before >= addresses.count)
}
