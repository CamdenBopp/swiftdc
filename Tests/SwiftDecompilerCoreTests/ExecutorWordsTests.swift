import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A runtime entry that takes a SerialExecutorRef or a TaskExecutorRef by
/// value takes two registers for it, the executor's identity and its witness
/// table (swift/include/swift/ABI/Executor.h:58-60). The generated table
/// wrote one letter for the parameter, so `mov x2, x0; mov x0, x19; mov x1,
/// x20; b swift_job_run` read `swift_job_run(?, self)`, and an isolated
/// deinit's report read `swift_task_reportUnexpectedExecutor("…", 33, true,
/// 58, self)` with the second word, `mov x5, #0`, left out.

/// The argument lists of every call to `callee` in `text`, each split at its
/// top-level commas: `[[]]` for one call that takes nothing.
private func argumentLists(of callee: String, in text: String) -> [[String]] {
    var lists: [[String]] = []
    var searchStart = text.startIndex
    while let found = text.range(of: callee + "(", range: searchStart..<text.endIndex) {
        searchStart = found.upperBound
        // A whole name: `swift_job_run(` must not match inside a longer one.
        if found.lowerBound > text.startIndex {
            let before = text[text.index(before: found.lowerBound)]
            if before.isLetter || before.isNumber || before == "_" { continue }
        }
        var depth = 1
        var index = found.upperBound
        while index < text.endIndex, depth > 0 {
            if text[index] == "(" { depth += 1 } else if text[index] == ")" { depth -= 1 }
            if depth > 0 { index = text.index(after: index) }
        }
        let inner = text[found.upperBound..<index]
        lists.append(inner.isEmpty ? [] : DisassembledFunction.splitTopLevelArguments(inner))
    }
    return lists
}

/// Every row of the table whose declaration passes an executor by value,
/// with the registers it takes (swift/include/swift/Runtime/Concurrency.h).
@Test func anExecutorReferenceIsTwoRegistersInTheRuntimeTable() {
    let expected: [String: Int] = [
        // :995, :952, :959, :963, :968, :1169, :1191: one executor.
        "swift_executor_isComplexEquality": 2, "swift_task_checkIsolated": 2,
        "swift_task_invokeSwiftCheckIsolated": 2, "swift_task_isIsolatingCurrentContext": 2,
        "swift_task_invokeSwiftIsIsolatingCurrentContext": 2, "swift_task_isMainExecutor": 2,
        "swift_task_isCurrentExecutor": 2,
        // :616, one TaskExecutorRef.
        "swift_task_pushTaskExecutorPreference": 2,
        // :1137, :1144, :936, :926, :1256: a job or task, then one executor.
        "swift_job_run": 3, "swift_job_run_on_task_executor": 3, "swift_task_enqueue": 3,
        "swift_task_enqueueTaskOnExecutor": 3, "swift_task_immediate": 3,
        // :1234, one executor and the flags.
        "swift_task_isCurrentExecutorWithFlags": 3,
        // :1151, the job and both executors.
        "swift_job_run_on_serial_and_task_executor": 5,
        // :1238, the file name, its length, whether it is ASCII, the line
        // and the executor.
        "swift_task_reportUnexpectedExecutor": 6,
    ]
    for (callee, registers) in expected.sorted(by: { $0.key < $1.key }) {
        #expect(DisassembledFunction.cPrototype(of: callee)?.parameters.count == registers, "\(callee)")
        #expect(DisassembledFunction.knownCArity(of: callee) == registers, "\(callee)")
    }
    // The typed layout, which the Bool sends this one through, places all six.
    #expect(Disassembler.cPrototypeLayout(callee: "swift_task_reportUnexpectedExecutor")?.slots.count == 6)
}

@Test func aRuntimeParameterOfOneWordStaysOneRegister() {
    // Concurrency.h:989: an object, its type and a witness table, three
    // parameters of one word each.
    #expect(DisassembledFunction.cPrototype(of: "swift_task_isOnExecutor")?.parameters.count == 3)
    // A job alone, and three words that are no executor.
    #expect(DisassembledFunction.cPrototype(of: "swift_task_enqueueMainExecutor")?.parameters.count == 1)
    #expect(DisassembledFunction.cPrototype(of: "swift_arrayDestroy")?.parameters.count == 3)
    // `SerialExecutorRef (void)`, a result: Concurrency.h:1165.
    #expect(DisassembledFunction.knownCArity(of: "swift_task_getMainExecutor") == 0)
}

@Test func anExecutorReferencePassesBothItsWordsIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libExecutorWords.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        for flat in [false, true] {
            let text = functions.map { flat ? $0.renderPseudo() : $0.renderStructured() }.joined(separator: "\n")
            func calls(_ callee: String) throws -> [[String]] {
                let lists = argumentLists(of: callee, in: text)
                try #require(!lists.isEmpty, "\(level) \(callee)\n\(text)")
                return lists
            }
            // The job, the executor's identity and its witness table.
            for call in try calls("swift_job_run") {
                #expect(call.count == 3 && !call.contains("…"), "\(level) \(call)")
                // `mov x0, x19; mov x1, x20`: the job is a word the caller
                // was handed, the identity is `self`. At -Onone the call
                // is in `runSynchronously(on:)`, with nothing tracked.
                #expect(Array(call.prefix(2)) == (level == "Onone" ? ["?", "?"] : ["?", "self"]), "\(level) \(call)")
            }
            for call in try calls("swift_job_run_on_task_executor") {
                #expect(call.count == 3 && !call.contains("…"), "\(level) \(call)")
            }
            // The job and two executors.
            for call in try calls("swift_job_run_on_serial_and_task_executor") {
                #expect(call.count == 5 && !call.contains("…"), "\(level) \(call)")
            }
            // `mov x4, x20; mov x5, #0`: a default actor's executor is the
            // actor and no witness table.
            for call in try calls("swift_task_reportUnexpectedExecutor") {
                #expect(call.count == 6, "\(level) \(call)")
                #expect(call.dropFirst().first == "33" && call.dropFirst(2).first == "true", "\(level) \(call)")
                #expect(call.last == "0", "\(level) \(call)")
            }
        }
    }
}
