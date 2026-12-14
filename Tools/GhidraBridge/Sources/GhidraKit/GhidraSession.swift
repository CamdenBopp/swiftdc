import Foundation
import SwiftJava
import SwiftJavaJNICore

public enum GhidraBridgeError: Error, CustomStringConvertible {
    case importFailed(String)
    case notAFunction(String)
    case decompilerRefused

    public var description: String {
        switch self {
        case .importFailed(let path): "Ghidra did not import \(path)"
        case .notAFunction(let what): "Ghidra's function iterator returned something else: \(what)"
        case .decompilerRefused: "Ghidra's decompiler would not open the program"
        }
    }
}

/// One headless Ghidra in this process: a temporary project, the programs
/// imported into it, and the decompiler. Ghidra initializes once per JVM.
public final class GhidraSession {
    public let environment: JNIEnvironment
    private let project: GhidraProject

    /// With `projectDirectory`, the project is created there under
    /// `projectName` and kept, so `save` leaves something the Ghidra GUI
    /// can open; without it the project is temporary.
    public init(environment: JNIEnvironment, projectDirectory: String? = nil,
                projectName: String = "swiftdc", reopen: Bool = false) throws {
        self.environment = environment
        // Only Utility.jar is on the JVM's classpath. The launcher finds
        // the module jars and adds them to GhidraClassLoader, so it runs
        // before any other Ghidra class is looked up.
        let layout = try JavaClass<GhidraLauncher>(environment: environment).initializeGhidraEnvironment()
        let application = try JavaClass<Application>(environment: environment)
        if !application.isInitialized() {
            let configuration = HeadlessGhidraApplicationConfiguration(environment: environment)
            application.initializeApplication(layout, configuration)
        }
        if reopen, let projectDirectory {
            project = try JavaClass<GhidraProject>(environment: environment)
                .openProject(projectDirectory, projectName)
            return
        }
        let directory = projectDirectory.map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory
                .appendingPathComponent("swiftdc-ghidra-\(ProcessInfo.processInfo.processIdentifier)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        project = try JavaClass<GhidraProject>(environment: environment)
            .createProject(directory.path, projectName, projectDirectory == nil)
    }

    /// A program `save` stored earlier, as it was saved: no import, no
    /// analysis.
    public func openSaved(_ name: String) throws -> Program {
        guard let program = try project.openProgram("/", name, true) else {
            throw GhidraBridgeError.importFailed(name)
        }
        return program
    }

    /// Stores `program` at the project's root under its own name.
    public func save(_ program: Program) throws {
        try project.saveAs(program, "/", program.getName(), true)
    }

    /// Imports `path` and runs Ghidra's auto-analysis on it.
    public func open(_ path: String) throws -> Program {
        let file = File(path, environment: environment)
        guard let program = try project.importProgram(file) else {
            throw GhidraBridgeError.importFailed(path)
        }
        try JavaClass<GhidraProject>(environment: environment).analyze(program)
        return program
    }

    /// Every function in address order.
    public func functions(of program: Program) throws -> [Function] {
        var result: [Function] = []
        let iterator = program.getFunctionManager().getFunctions(true)!
        while iterator.hasNext() {
            guard let next = iterator.next() else { continue }
            guard let function = next.as(Function.self) else {
                throw GhidraBridgeError.notAFunction(next.toString())
            }
            result.append(function)
        }
        return result
    }

    /// Runs `edit` inside one program transaction, committed when it
    /// returns and rolled back when it throws.
    public func transaction<T>(_ program: Program, _ description: String, _ edit: () throws -> T) rethrows -> T {
        let id = program.startTransaction(description)
        do {
            let value = try edit()
            _ = program.endTransaction(id, true)
            return value
        } catch {
            _ = program.endTransaction(id, false)
            throw error
        }
    }

    /// Decompiles each function whose name contains `filter` (every
    /// function when nil) and hands its name, entry and C to `body`. A
    /// function the decompiler fails on is reported as a C comment.
    public func decompile(_ program: Program, matching filter: String?, timeout: Int32,
                          _ body: (String, UInt64, String) throws -> Void) throws {
        let decompiler = DecompInterface(environment: environment)
        defer { decompiler.dispose() }
        guard decompiler.openProgram(program) else { throw GhidraBridgeError.decompilerRefused }
        let monitor = try JavaClass<TaskMonitor>(environment: environment).DUMMY
        for function in try functions(of: program) {
            let name = function.getName()
            if let filter, !name.contains(filter) { continue }
            let entry = UInt64(bitPattern: function.getEntryPoint().getOffset())
            guard let results = decompiler.decompileFunction(function, timeout, monitor) else { continue }
            if results.decompileCompleted(), let decompiled = results.getDecompiledFunction() {
                try body(name, entry, decompiled.getC())
            } else {
                try body(name, entry, "/* Ghidra could not decompile this: \(results.getErrorMessage()) */")
            }
        }
    }

    public func close() {
        project.close()
    }
}
