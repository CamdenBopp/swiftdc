import Testing
@testable import SwiftDecompilerCore

/// Sprint E12-a. The runtime's signature table kept each entry's result
/// class and dropped the declaration's `NoReturn`. It is carried now, as a
/// fact nothing reads yet: `swift_errorInMain` never returns,
/// `swift_deallocObject` returns nothing and does return.
@Test func aRuntimeEntryNeverReturnsOnlyWhereItsDeclarationSaysSo() {
    #expect(SwiftRuntimeSignatures.neverReturns == [
        "swift_deletedMethodError", "swift_errorInMain",
        "swift_task_asyncMainDrainQueue", "swift_task_drainGlobalExecutor",
    ])
    // Every one of them is an entry the table holds, declared `void`.
    for name in SwiftRuntimeSignatures.neverReturns {
        #expect(SwiftRuntimeSignatures.table[name]?.hasPrefix("v") == true, "\(name)")
    }
    // Returning nothing is not never returning.
    for name in ["swift_deallocObject", "swift_release", "swift_beginAccess", "swift_once"]
    where SwiftRuntimeSignatures.table[name] != nil {
        #expect(!SwiftRuntimeSignatures.neverReturns.contains(name), "\(name)")
    }
    let voids = SwiftRuntimeSignatures.table.filter { $0.value.hasPrefix("v") }
    #expect(voids.count > SwiftRuntimeSignatures.neverReturns.count * 10)
}
