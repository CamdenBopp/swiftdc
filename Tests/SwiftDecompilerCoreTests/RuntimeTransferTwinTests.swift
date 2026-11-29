import Foundation
import MachOKit
import Testing
@testable import SwiftDecompilerCore

/// A tail branch to `swift_task_switch` with a resume address in x0 is an
/// executor hop, and one to `swift_task_future_wait` with a resume address
/// in x2 is a suspension, when the callee is the concurrency runtime's. Both
/// were decided by the callee's name. With the names defined in the image
/// (hoptwin.s, -DTWIN: each returns to its caller and never runs the address
/// it was handed), `_hop_owner` rendered `await hop_to_executor(generic)` and
/// `_hop_resume` was titled as entered after that hop. hoptwin.s states each
/// body's true behaviour.
private func functions(_ image: String) async throws -> [DisassembledFunction]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    return try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path)
    }
}

private func named(_ name: String, in functions: [DisassembledFunction]) throws -> DisassembledFunction {
    try #require(functions.first { $0.symbol == name || $0.displayName == name },
                 "\(name) is not among \(functions.map(\.displayName))")
}

@Test func aTaskSwitchBoundToTheRuntimeIsAnExecutorHopIfPresent() async throws {
    guard let functions = try await functions("libHopReal.dylib") else { return }
    let owner = try named("_hop_owner", in: functions)
    let resume = try named("_hop_resume", in: functions)
    for text in [owner.renderStructured(), owner.renderPseudo()] {
        #expect(text.contains("await hop_to_executor"), Comment(rawValue: text))
    }
    #expect(resume.asyncFunclet?.parent == owner.startAddress)
    #expect(resume.renderStructured().contains("entered after the executor hop"))
}

@Test(arguments: ["libHopTwin.dylib", "libHopForeign.dylib"])
func aTaskSwitchNameTwinIsNotAnExecutorHopIfPresent(image: String) async throws {
    guard let functions = try await functions(image) else { return }
    let owner = try named("_hop_owner", in: functions)
    let resume = try named("_hop_resume", in: functions)
    for text in [owner.renderStructured(), owner.renderPseudo()] {
        #expect(!text.contains("hop_to_executor"), Comment(rawValue: text))
        #expect(!text.contains("await"), Comment(rawValue: text))
        // What the body does is still there: its store and its branch.
        #expect(text.contains("mem64[x22 + 0x10] = 7"), Comment(rawValue: text))
        #expect(text.contains("swift_task_switch("), Comment(rawValue: text))
    }
    #expect(owner.asyncFunclet == nil)
    #expect(resume.asyncFunclet == nil)
    #expect(!resume.renderStructured().contains("resume #"))
}

@Test func aRuntimeWaitBoundToTheRuntimeSuspendsIfPresent() async throws {
    guard let functions = try await functions("libHopReal.dylib") else { return }
    let owner = try named("_wait_owner", in: functions)
    let resume = try named("_wait_resume", in: functions)
    #expect(owner.renderStructured().contains("await"), Comment(rawValue: owner.renderStructured()))
    #expect(resume.asyncFunclet?.parent == owner.startAddress)
}

@Test(arguments: ["libHopTwin.dylib", "libHopForeign.dylib"])
func aRuntimeWaitNameTwinDoesNotSuspendIfPresent(image: String) async throws {
    guard let functions = try await functions(image) else { return }
    let owner = try named("_wait_owner", in: functions)
    let resume = try named("_wait_resume", in: functions)
    for text in [owner.renderStructured(), owner.renderPseudo()] {
        #expect(!text.contains("await"), Comment(rawValue: text))
        #expect(text.contains("swift_task_future_wait("), Comment(rawValue: text))
    }
    #expect(owner.asyncFunclet == nil)
    #expect(resume.asyncFunclet == nil)
}

/// The contract itself: the name and the providing image, both.
@Test func aConcurrencyEntryIsTheRuntimesOnlyByNameAndProvider() {
    let runtime = "/usr/lib/swift/libswift_Concurrency.dylib"
    let real = RuntimeFunctionReference(rawSymbol: "_swift_task_switch", libraryName: runtime)
    #expect(real.permitsConcurrencyIdentity(named: "swift_task_switch"))
    #expect(real.permitsConcurrencyIdentity(named: "_swift_task_switch"))
    // The runtime's entry, asked for under another of its names.
    #expect(!real.permitsConcurrencyIdentity(named: "swift_task_future_wait"))
    let backDeployed = RuntimeFunctionReference(
        rawSymbol: "_swift_task_switch", libraryName: "@rpath/libswift_Concurrency.dylib")
    #expect(backDeployed.permitsConcurrencyIdentity(named: "swift_task_switch"))
    for library in ["/usr/lib/swift/libswiftCore.dylib", "@rpath/libHopTwin.dylib", "/usr/lib/libobjc.A.dylib"] {
        let other = RuntimeFunctionReference(rawSymbol: "_swift_task_switch", libraryName: library)
        #expect(!other.permitsConcurrencyIdentity(named: "swift_task_switch"), "\(library)")
    }
}

/// The shared-cache form of the same proof: an exact, plain export of the
/// runtime's image, inside its code.
@Test func cacheConcurrencyExportsRejectForeignImagesFlagsAndOffsetsIfPresent() throws {
    let path = "Fixtures/Sample/libResultIdentity.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let image = try BinaryLoader.load(path: path)
    var exported = try #require(image.exportedSymbols.first { $0.name == "_result_identity_make" })
    exported.name = "_swift_task_switch"
    exported.offset = 32
    exported.flags = ExportSymbolFlags(rawValue: 0)
    func table(_ symbol: ExportedSymbol, imagePath: String = "/usr/lib/swift/libswift_Concurrency.dylib",
               base: UInt64 = 0x1000, text: Range<UInt64> = 0x1000..<0x2000) -> [UInt64: Set<String>] {
        CacheSymbolResolver.concurrencyExports([symbol], imagePath: imagePath, base: base, text: text)
    }
    #expect(table(exported)[0x1020] == Set(["swift_task_switch"]))
    #expect(table(exported, imagePath: "/usr/lib/swift/libswiftCore.dylib").isEmpty)
    #expect(table(exported, imagePath: "@rpath/libHopTwin.dylib").isEmpty)
    for raw in [Int32(1), 2, ExportSymbolFlags.weak_definition.rawValue, ExportSymbolFlags.reexport.rawValue,
                ExportSymbolFlags.stub_and_resolver.rawValue] {
        var changed = exported
        changed.flags = ExportSymbolFlags(rawValue: raw)
        #expect(table(changed).isEmpty, Comment(rawValue: "export flags \(raw)"))
    }
    let offsets: [Int?] = [nil, -1, 0x2000, Int.max]
    for offset in offsets {
        var changed = exported
        changed.offset = offset
        #expect(table(changed).isEmpty)
    }
    #expect(table(exported, base: UInt64.max - 15, text: 0..<64).isEmpty)
}

/// The host's shared cache: the runtime's own exports are its entries, at
/// their exact address and under their own name only. Reads the cache; runs
/// none of it. Returns early on a host without one.
@Test func cacheConcurrencyContractsUseTheRuntimesOwnExportsIfAvailable() throws {
    let runtimePath = "/usr/lib/swift/libswift_Concurrency.dylib"
    guard let runtime = try? BinaryLoader.loadFromDyldCache(cachePath: nil, selector: .path(runtimePath))
    else { return }
    let full = try #require(runtime.fullCache)
    let resolver = try #require(CacheSymbolResolver(machO: runtime))
    func address(_ symbol: String, in image: MachOFile) throws -> UInt64 {
        let text = try #require(image.loadCommands.infos(of: LoadCommand.segment64).first { $0.segmentName == "__TEXT" })
        let exported = try #require(image.exportedSymbols.first { $0.name == symbol })
        let offset = try #require(exported.offset)
        try #require(offset >= 0 && exported.flags.rawValue == 0)
        return UInt64(text.vmaddr) + UInt64(offset)
    }
    for name in ["swift_task_switch", "swift_task_future_wait", "swift_asyncLet_get"] {
        let target = try address("_" + name, in: runtime)
        #expect(resolver.concurrencyRuntimeContract(forCallTarget: target, named: name), "\(name)")
        #expect(resolver.concurrencyRuntimeContract(forCallTarget: target, named: "_" + name), "\(name)")
        #expect(!resolver.concurrencyRuntimeContract(forCallTarget: target + 4, named: name), "\(name) interior")
        let other = name == "swift_task_switch" ? "swift_task_future_wait" : "swift_task_switch"
        #expect(!resolver.concurrencyRuntimeContract(forCallTarget: target, named: other), "\(name) as \(other)")
    }
    // Another image's export is not the runtime's, whatever it is asked as.
    let corePath = "/usr/lib/swift/libswiftCore.dylib"
    let core = try #require(full.machOFiles().first { $0.imagePath == corePath })
    let retain = try address("_swift_retain", in: core)
    #expect(!resolver.concurrencyRuntimeContract(forCallTarget: retain, named: "swift_retain"))
    #expect(!resolver.concurrencyRuntimeContract(forCallTarget: retain, named: "swift_task_switch"))
}
