import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A funclet that makes a call opens the async extended frame record and
/// saves x22 in the word below the frame pointer. The escape analysis took
/// any store of the context pointer as an alias a callee could write
/// through, and declined every slot of the chain. asyncga.swift's `callGA`
/// (`await gaFunc(x)`, which returns x - 4) crosses such a funclet between
/// its two executor hops, and its last funclet read `return ?`.

private let tag: UInt32 = 0xb24403bd          // orr x29, x29, #0x1000000000000000
private let openFrame: UInt32 = 0xd10083ff    // sub sp, sp, #0x20
private let saveFrame: UInt32 = 0xa9017bfd    // stp x29, x30, [sp, #0x10]
private let saveContext: UInt32 = 0xf90007f6  // str x22, [sp, #8]
private let setFrame: UInt32 = 0x910043fd     // add x29, sp, #0x10
private let ret: UInt32 = 0xd65f03c0
private let prologue = [tag, openFrame, saveFrame, saveContext, setFrame]
// ldr x22, [sp, #8]; ldp x29, x30, [sp, #0x10]; and x29, x29, #0xefff…; add sp, sp, #0x20; ret
private let epilogue: [UInt32] = [0xf94007f6, 0xa9417bfd, 0x9243fbbd, 0x910083ff, ret]

private func save(_ words: [UInt32]) throws -> UInt64? {
    let engine = try #require(CapstoneEngine())
    let data = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let decoded = engine.disassemble(data, address: 0x1000)
    try #require(decoded.count == words.count)
    return AsyncContextEscapes.frameRecordSave(in: decoded.map {
        Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                    branchTarget: $0.branchTarget, detail: $0.detail)
    })
}

@Test func theFrameRecordsSaveOfTheContextIsRecognised() throws {
    #expect(try save(prologue + epilogue) == 0x100c)
    // Reloaded through the frame pointer: ldur x22, [x29, #-8].
    #expect(try save(prologue + [0xf85f83b6, ret]) == 0x100c)
}

@Test func anyOtherStoreOfTheContextIsStillAnAlias() throws {
    // No tag on x29: not the extended frame record.
    #expect(try save([openFrame, saveFrame, saveContext, setFrame] + epilogue) == nil)
    // x29 is set somewhere else: add x29, sp, #0x18.
    #expect(try save([tag, openFrame, saveFrame, saveContext, 0x910063fd] + epilogue) == nil)
    // A call before x29 is set: bl.
    #expect(try save([tag, openFrame, saveFrame, saveContext, 0x94000040, setFrame] + epilogue) == nil)
    // Two saves: str x22, [sp].
    #expect(try save([tag, openFrame, saveFrame, saveContext, 0xf90003f6, setFrame] + epilogue) == nil)
    // sp moves between the save and the frame pointer.
    #expect(try save([tag, openFrame, saveFrame, saveContext, openFrame, setFrame] + epilogue) == nil)
    // The slot is loaded into another register: ldr x8, [sp, #8].
    #expect(try save(prologue + [0xf94007e8] + epilogue) == nil)
    // The same through the frame pointer: ldur x9, [x29, #-8].
    #expect(try save(prologue + [0xf85f83a9] + epilogue) == nil)
    // A paired load covers the slot: ldp x21, x22, [sp].
    #expect(try save(prologue + [0xa9405bf5] + epilogue) == nil)
    // The frame's address is taken: add x0, sp, #8; mov x0, sp; sub x1, x29, #8.
    #expect(try save(prologue + [0x910023e0] + epilogue) == nil)
    #expect(try save(prologue + [0x910003e0] + epilogue) == nil)
    #expect(try save(prologue + [0xd10023a1] + epilogue) == nil)
    // The frame pointer is stored: str x29, [x0].
    #expect(try save(prologue + [0xf900001d] + epilogue) == nil)
}

@Test func aParameterCrossesAFuncletThatSavesTheContextIfPresent() async throws {
    let path = "Fixtures/Sample/libAsyncGA.opt.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let last = try #require(functions.first {
        $0.displayName.hasPrefix("(2) suspend resume partial function for AsyncGA.callGA(")
    })
    #expect(last.renderStructured().contains("return (arg0 - 4)"), "\(last.renderStructured())")
}
