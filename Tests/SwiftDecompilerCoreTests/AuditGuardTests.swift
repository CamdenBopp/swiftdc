import Foundation
import Testing

@Test func auditMemoryGuardPreservesChildExitStatus() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    for (script, code) in [("exit 0", 0), ("exit 1", 1), ("exit 23", 23), ("kill -TERM $$", 143)] {
        let out = directory.appendingPathComponent(String(code))
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["Tools/audit/guard.sh", out.path, "100", "--", "/bin/zsh", "-c", script]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationReason == .exit)
        #expect(process.terminationStatus == Int32(code))
        let log = try String(contentsOf: out.appendingPathComponent("mem.log"), encoding: .utf8)
        #expect(log.contains("exit \(code) after"))
    }
}

/// `footprint` asks the system for the guarded process's task, and on
/// 2026-12-28 that request blocked for good behind an unanswered
/// authorization dialog: every guard hung for two hours after its command
/// had exited, and with it the blast radius. With a `footprint` that never
/// answers the guard has to go on, fall back to RSS, and still kill.
@Test func auditMemoryGuardOutlivesAFootprintThatNeverAnswers() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let tools = directory.appendingPathComponent("bin")
    try FileManager.default.createDirectory(at: tools, withIntermediateDirectories: true)
    let fake = tools.appendingPathComponent("footprint")
    try "#!/bin/sh\nexec sleep 40\n".write(to: fake, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fake.path)
    var environment = ProcessInfo.processInfo.environment
    environment["PATH"] = tools.path + ":" + (environment["PATH"] ?? "/usr/bin:/bin")

    func guarded(_ name: String, limit: String, _ command: [String]) throws -> (status: Int32?, log: String) {
        let out = directory.appendingPathComponent(name)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["Tools/audit/guard.sh", out.path, limit, "--"] + command
        process.environment = environment
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        let deadline = Date().addingTimeInterval(30)
        while process.isRunning, Date() < deadline { Thread.sleep(forTimeInterval: 0.2) }
        let finished = !process.isRunning
        if !finished { process.terminate() }
        process.waitUntilExit()
        let log = (try? String(contentsOf: out.appendingPathComponent("mem.log"), encoding: .utf8)) ?? ""
        return (finished ? process.terminationStatus : nil, log)
    }

    // The command ends by itself: so does the guard, with its exit code.
    let ended = try guarded("ended", limit: "4000", ["/bin/zsh", "-c", "sleep 5; exit 7"])
    #expect(ended.status == 7)
    #expect(ended.log.contains("guarding on RSS"))
    // The command holds 200 MB against a limit of 50: the guard kills it.
    // It keeps writing to every page: an idle buffer of one repeated byte
    // is compressed out of RSS within a second on a host short of memory
    // (6 MB resident of 200, 2026-12-29), and RSS is all the guard has left
    // here.
    let holder = """
        import os, time
        x = bytearray(os.urandom(1 << 20)) * 200
        end = time.time() + 25
        while time.time() < end:
            for i in range(0, len(x), 4096): x[i] = (x[i] + 1) & 255
        """
    let killed = try guarded("killed", limit: "50", ["/usr/bin/python3", "-c", holder])
    #expect(killed.status == 143)
    #expect(killed.log.contains("KILLED at"))
}
