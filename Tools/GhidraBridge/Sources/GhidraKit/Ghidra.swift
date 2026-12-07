// The slice of Ghidra's Java API the bridge calls, declared for
// swift-java's JNI macros. Each declaration names the Java class or
// interface and mirrors one method's Java signature (checked with
// `javap` against Ghidra 12.2); the macros generate the JNI calls. A Java
// method that declares checked exceptions is `throws` here, so a Java
// exception arrives as a Swift error instead of being left pending.
import SwiftJava
import SwiftJavaJNICore

// MARK: Startup

@JavaClass("utility.application.ApplicationLayout")
open class ApplicationLayout: JavaObject {}

@JavaClass("ghidra.GhidraApplicationLayout")
open class GhidraApplicationLayout: ApplicationLayout {}

@JavaClass("ghidra.GhidraLauncher")
open class GhidraLauncher: JavaObject {}

extension JavaClass<GhidraLauncher> {
    /// Finds the installation's module jars, adds them to the
    /// `GhidraClassLoader`, and returns the layout.
    @JavaStaticMethod
    public func initializeGhidraEnvironment() throws -> GhidraApplicationLayout!
}

@JavaClass("ghidra.framework.ApplicationConfiguration")
open class ApplicationConfiguration: JavaObject {}

@JavaClass("ghidra.framework.HeadlessGhidraApplicationConfiguration")
open class HeadlessGhidraApplicationConfiguration: ApplicationConfiguration {
    @JavaMethod
    @_nonoverride public convenience init(environment: JNIEnvironment? = nil)
}

@JavaClass("ghidra.framework.Application")
open class Application: JavaObject {}

extension JavaClass<Application> {
    @JavaStaticMethod
    public func initializeApplication(_ layout: ApplicationLayout?, _ configuration: ApplicationConfiguration?)

    @JavaStaticMethod
    public func isInitialized() -> Bool
}

// MARK: Projects and programs

@JavaClass("java.io.File")
open class File: JavaObject {
    @JavaMethod
    @_nonoverride public convenience init(_ path: String, environment: JNIEnvironment? = nil)
}

@JavaClass("ghidra.base.project.GhidraProject")
open class GhidraProject: JavaObject {
    @JavaMethod
    open func importProgram(_ file: File?) throws -> Program!

    /// Stores a program in the project's `folder` as `name`. A program
    /// fresh from `importProgram` is not a project file yet, so `save`
    /// does not apply to it.
    @JavaMethod
    open func saveAs(_ program: Program?, _ folder: String, _ name: String, _ overwrite: Bool) throws

    @JavaMethod
    open func openProgram(_ folder: String, _ name: String, _ readOnly: Bool) throws -> Program!

    @JavaMethod
    open func close()
}

extension JavaClass<GhidraProject> {
    @JavaStaticMethod
    public func openProject(_ directory: String, _ name: String) throws -> GhidraProject!

    @JavaStaticMethod
    public func createProject(_ directory: String, _ name: String, _ temporary: Bool) throws -> GhidraProject!

    /// Runs Ghidra's default auto-analysis to completion.
    @JavaStaticMethod
    public func analyze(_ program: Program?)
}

@JavaInterface("ghidra.program.model.listing.Program")
public struct Program {
    @JavaMethod
    public func getFunctionManager() -> FunctionManager!

    @JavaMethod
    public func getImageBase() -> Address!

    @JavaMethod
    public func getName() -> String

    @JavaMethod
    public func startTransaction(_ description: String) -> Int32

    @JavaMethod
    public func endTransaction(_ id: Int32, _ commit: Bool) -> Bool
}

@JavaInterface("ghidra.program.model.listing.FunctionManager")
public struct FunctionManager {
    @JavaMethod
    public func getFunctionCount() -> Int32

    @JavaMethod
    public func getFunctions(_ forward: Bool) -> FunctionIterator!
}

/// `FunctionIterator` is a `java.util.Iterator<Function>`; erased, its
/// `next()` returns `Object`.
@JavaInterface("ghidra.program.model.listing.FunctionIterator")
public struct FunctionIterator {
    @JavaMethod
    public func hasNext() -> Bool

    @JavaMethod
    public func next() -> JavaObject!
}

@JavaInterface("ghidra.program.model.listing.Function")
public struct Function {
    @JavaMethod
    public func getName() -> String

    @JavaMethod
    public func setName(_ name: String, _ source: SourceType?) throws

    @JavaMethod
    public func getComment() -> String

    @JavaMethod
    public func setComment(_ comment: String)

    @JavaMethod
    public func getEntryPoint() -> Address!

    @JavaMethod
    public func getSymbol() -> Symbol!

    @JavaMethod
    public func isThunk() -> Bool
}

@JavaInterface("ghidra.program.model.symbol.Symbol")
public struct Symbol {
    @JavaMethod
    public func getSource() -> SourceType!
}

@JavaInterface("ghidra.program.model.address.Address")
public struct Address {
    @JavaMethod
    public func getOffset() -> Int64
}

@JavaClass("ghidra.program.model.symbol.SourceType")
open class SourceType: JavaObject {}

extension JavaClass<SourceType> {
    @JavaStaticField(isFinal: true)
    public var USER_DEFINED: SourceType!

    @JavaStaticField(isFinal: true)
    public var IMPORTED: SourceType!

    @JavaStaticField(isFinal: true)
    public var DEFAULT: SourceType!
}

// MARK: Decompiler

@JavaInterface("ghidra.util.task.TaskMonitor")
public struct TaskMonitor {}

extension JavaClass<TaskMonitor> {
    @JavaStaticField(isFinal: true)
    public var DUMMY: TaskMonitor!
}

@JavaClass("ghidra.app.decompiler.DecompInterface")
open class DecompInterface: JavaObject {
    @JavaMethod
    @_nonoverride public convenience init(environment: JNIEnvironment? = nil)

    @JavaMethod
    open func openProgram(_ program: Program?) -> Bool

    @JavaMethod
    open func decompileFunction(_ function: Function?, _ timeoutSeconds: Int32, _ monitor: TaskMonitor?) -> DecompileResults!

    @JavaMethod
    open func dispose()
}

@JavaClass("ghidra.app.decompiler.DecompileResults")
open class DecompileResults: JavaObject {
    @JavaMethod
    open func decompileCompleted() -> Bool

    @JavaMethod
    open func getErrorMessage() -> String

    @JavaMethod
    open func getDecompiledFunction() -> DecompiledFunction!
}

@JavaClass("ghidra.app.decompiler.DecompiledFunction")
open class DecompiledFunction: JavaObject {
    @JavaMethod
    open func getC() -> String
}
