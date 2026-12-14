import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint F06-b. A direct method no branch in the image reaches was read
/// as an ordinary IMP, with `_cmd` in x1: `relay:to:`, which sends
/// `[self listed:b of:a]`, rendered `[self listed:arg0 of:?]`. Its entry
/// is the evidence: clang opens a direct method with the nil test
/// objc_msgSend would have made, and returns zero. objcdirectentry.m
/// states each body's behaviour.
private let images = ["libObjCDirectEntry.O0.dylib", "libObjCDirectEntry.O1.dylib"]

private func functions(in image: String) async throws -> [DisassembledFunction]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    // Filtered: the whole-file array path names a local method symbol
    // `sub_…` (the open defect ObjCDirectTests notes).
    return try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "[DEBox ")
    }
}

private func method(_ selector: String, in functions: [DisassembledFunction]) throws -> DisassembledFunction {
    try #require(functions.first { $0.displayName == "-[DEBox \(selector)]" }, "\(selector)")
}

@Test(arguments: images)
func anUncalledDirectMethodReadsItsArgumentsFromX1IfPresent(image: String) async throws {
    guard let functions = try await functions(in: image) else { return }
    for render in [{ (f: DisassembledFunction) in f.renderStructured() }, { $0.renderPseudo() }] {
        // a in x1, b in x2: sent on swapped.
        #expect(render(try method("relay:to:", in: functions)).contains("[self listed:arg1 of:arg0]"))
        #expect(render(try method("poke:", in: functions)).contains("[self note:arg0]"))
        #expect(render(try method("half:", in: functions)).contains("[self listed:arg0 of:(arg0 + 1)]"))
    }
}

@Test(arguments: images)
func aDirectEntryIsProvenByItsNilTestIfPresent(image: String) async throws {
    guard let functions = try await functions(in: image) else { return }
    for selector in ["relay:to:", "poke:", "second:of:", "half:"] {
        #expect(ObjCDirectEntryProof.nilReceiverReturnsZero(try method(selector, in: functions)), "\(selector)")
    }
    // Empty: unoptimized it keeps the test, optimized it is one `ret`.
    let ignore = try method("ignore:", in: functions)
    #expect(ObjCDirectEntryProof.nilReceiverReturnsZero(ignore) == (image == "libObjCDirectEntry.O0.dylib"))
    // A listed method opens with no such test.
    #expect(!ObjCDirectEntryProof.nilReceiverReturnsZero(try method("listed:of:", in: functions)))
}

/// Ordinary implementations named like methods, in no method list and
/// never branched to. Each takes `_cmd`: a in x2, b in x3.
@Test(arguments: images)
func anOrdinaryImplementationIsNotProvenDirectIfPresent(image: String) async throws {
    guard let functions = try await functions(in: image) else { return }
    for selector in ["latePlain:of:", "lateArgument:of:", "lateSeven:of:", "lateCall:of:", "lateStore:of:",
                     "lateBoth:of:"] {
        let late = try method(selector, in: functions)
        #expect(!ObjCDirectEntryProof.nilReceiverReturnsZero(late), "\(selector)")
        for text in [late.renderStructured(), late.renderPseudo()] {
            // Unoptimized, the receiver is reloaded from a strong local.
            #expect(text.contains(" listed:arg0 of:arg1]"), "\(selector): \(text)")
        }
    }
}

private func decoded(_ words: [UInt32]) -> DisassembledFunction? {
    guard let engine = CapstoneEngine() else { return nil }
    let bytes = words.flatMap { word in (0..<4).map { UInt8((word >> ($0 * 8)) & 0xff) } }
    let instructions = engine.disassemble(Data(bytes), address: 0).map {
        Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                    branchTarget: $0.branchTarget, detail: $0.detail)
    }
    return DisassembledFunction(symbol: "-[C m]", demangledName: "-[C m]", startAddress: 0,
                                instructions: instructions, source: .symbol)
}

/// The walk's rules one at a time, on authored bodies: what the nil path
/// may do, and what it must decide on.
private let bodies: [(name: String, assembly: String, words: [UInt32], proven: Bool)] = [
    ("bare ret decides nothing", "ret", [0xd65f03c0], false),
    ("cbz taken to ret", "cbz x0, 1f; mov x0, #5; 1: ret", [0xb4000040, 0xd28000a0, 0xd65f03c0], true),
    ("cbnz falls through to ret", "cbnz x0, 1f; ret; 1: mov x0, #5; ret", [0xb5000040, 0xd65f03c0, 0xd28000a0, 0xd65f03c0], true),
    ("the nil path loops", "1: cbz x0, 1b; ret", [0xb4000000, 0xd65f03c0], false),
    ("a store through the caller's x29", "str xzr, [x29, #-8]; cbz x0, 1f; nop; 1: ret", [0xf81f83bf, 0xb4000040, 0xd503201f, 0xd65f03c0], false),
    ("a store through x29 set from sp", "mov x29, sp; str xzr, [x29, #-8]; cbz x0, 1f; nop; 1: ret", [0x910003fd, 0xf81f83bf, 0xb4000040, 0xd503201f, 0xd65f03c0], true),
    ("x29 moved off the frame again", "mov x29, sp; mov x29, x1; str xzr, [x29, #-8]; cbz x0, 1f; nop; 1: ret", [0x910003fd, 0xaa0103fd, 0xf81f83bf, 0xb4000040, 0xd503201f, 0xd65f03c0], false),
    ("b.eq on a compare of self", "cmp x0, #0; b.eq 1f; mov x0, #1; 1: ret", [0xf100001f, 0x54000040, 0xd2800020, 0xd65f03c0], true),
    ("b.ne on a compare of self", "cmp x0, #0; b.ne 1f; ret; 1: mov x0, #1; ret", [0xf100001f, 0x54000041, 0xd65f03c0, 0xd2800020, 0xd65f03c0], true),
    ("a compare of self against one", "cmp x0, #1; b.ne 1f; mov x0, #1; 1: ret", [0xf100041f, 0x54000041, 0xd2800020, 0xd65f03c0], true),
    ("a later compare of an unknown", "cmp x0, #0; cmp x1, #0; b.eq 1f; nop; 1: ret", [0xf100001f, 0xf100003f, 0x54000040, 0xd503201f, 0xd65f03c0], false),
    ("flags another instruction set", "cmp x0, #0; adds x1, x1, #1; b.eq 1f; nop; 1: ret", [0xf100001f, 0xb1000421, 0x54000040, 0xd503201f, 0xd65f03c0], false),
    ("another condition", "cmp x0, #0; b.lt 1f; nop; 1: ret", [0xf100001f, 0x5400004b, 0xd503201f, 0xd65f03c0], false),
    ("x0 replaced on the nil path", "cbz x0, 1f; ret; 1: mov x0, x1; ret", [0xb4000040, 0xd65f03c0, 0xaa0103e0, 0xd65f03c0], false),
    ("x0 set to zero on the nil path", "cbz x0, 1f; ret; 1: mov x0, #0; ret", [0xb4000040, 0xd65f03c0, 0xd2800000, 0xd65f03c0], true),
    ("x0 set to seven on the nil path", "cbz x0, 1f; ret; 1: mov x0, #7; ret", [0xb4000040, 0xd65f03c0, 0xd28000e0, 0xd65f03c0], false),
    ("a test of an argument", "cbz x1, 1f; nop; 1: ret", [0xb4000041, 0xd503201f, 0xd65f03c0], false),
    ("a test of a copy of self", "mov x8, x0; cbz x8, 1f; nop; 1: ret", [0xaa0003e8, 0xb4000048, 0xd503201f, 0xd65f03c0], true),
    ("csel picks zero for nil", "cmp x0, #0; csel x0, xzr, x2, eq; ret", [0xf100001f, 0x9a8203e0, 0xd65f03c0], true),
    ("csel picks the argument for nil", "cmp x0, #0; csel x0, xzr, x2, ne; ret", [0xf100001f, 0x9a8213e0, 0xd65f03c0], false),
    ("csinc adds one on the nil lane", "cmp x0, #0; csinc x0, x1, xzr, ne; ret", [0xf100001f, 0x9a9f1420, 0xd65f03c0], false),
    ("csinc keeps zero on the nil lane", "cmp x0, #0; csinc x0, xzr, x1, eq; ret", [0xf100001f, 0x9a8107e0, 0xd65f03c0], true),
    ("a call on the nil path", "cbz x0, 1f; ret; 1: bl 2f; mov x0, #0; ret; 2: ret", [0xb4000040, 0xd65f03c0, 0x94000003, 0xd2800000, 0xd65f03c0, 0xd65f03c0], false),
    ("an indirect branch", "cbz x0, 1f; ret; 1: br x1", [0xb4000040, 0xd65f03c0, 0xd61f0020], false),
    ("a bit test", "tbz x0, #0, 1f; nop; 1: ret", [0x36000040, 0xd503201f, 0xd65f03c0], false),
    ("a store through an argument", "cbz x0, 1f; ret; 1: str xzr, [x1]; ret", [0xb4000040, 0xd65f03c0, 0xf900003f, 0xd65f03c0], false),
    ("a store with an index", "cbz x0, 1f; ret; 1: str xzr, [sp, x1]; ret", [0xb4000040, 0xd65f03c0, 0xf8216bff, 0xd65f03c0], false),
    ("a frame pushed and popped", "stp x29, x30, [sp, #-16]!; cbz x0, 1f; nop; 1: ldp x29, x30, [sp], #16; ret", [0xa9bf7bfd, 0xb4000040, 0xd503201f, 0xa8c17bfd, 0xd65f03c0], true),
    ("self spilled and reloaded", "str x0, [sp, #8]; ldr x8, [sp, #8]; cbnz x8, 1f; ret; 1: mov x0, #1; ret", [0xf90007e0, 0xf94007e8, 0xb5000048, 0xd65f03c0, 0xd2800020, 0xd65f03c0], true),
    ("a spill partly overwritten", "64 nops, then cbz x0 over a nop", [0xf90007e0, 0xb9000fe1, 0xf94007e8, 0xb5000048, 0xd65f03c0, 0xd2800020, 0xd65f03c0], false),
    ("a neighbouring word written", "62 nops, then cbz x0 over a nop", [0xf90007e0, 0xf9000be1, 0xf94007e8, 0xb5000048, 0xd65f03c0, 0xd2800020, 0xd65f03c0], true),
    ("a spill reloaded at another width", "str x0, [sp, #8]; ldr w8, [sp, #8]; cbnz w8, 1f; ret; 1: mov x0, #1; ret", [0xf90007e0, 0xb9400be8, 0x35000048, 0xd65f03c0, 0xd2800020, 0xd65f03c0], false),
    ("a byte stored over the spill", "64 nops, then cbz x0 over a nop", [0xf90007e0, 0x390023e1, 0xf94007e8, 0xb5000048, 0xd65f03c0, 0xd2800020, 0xd65f03c0], false),
    ("a spill through x29 read through sp", "62 nops, then cbz x0 over a nop", [0xd10083ff, 0x910043fd, 0xf81f83a0, 0xf94007e8, 0xb5000048, 0xd65f03c0, 0xd2800020, 0xd65f03c0], true),
    ("sp moved after the spill", "str x0, [sp, #8]; sub sp, sp, #16; ldr x8, [sp, #8]; cbnz x8, 1f; ret; 1: mov x0, #1; ret", [0xf90007e0, 0xd10043ff, 0xf94007e8, 0xb5000048, 0xd65f03c0, 0xd2800020, 0xd65f03c0], false),
    ("a pair stored, the second word read", "stp x1, x0, [sp]; ldr x8, [sp, #8]; cbnz x8, 1f; ret; 1: mov x0, #1; ret", [0xa90003e1, 0xf94007e8, 0xb5000048, 0xd65f03c0, 0xd2800020, 0xd65f03c0], true),
    ("the result through a frame word", "62 nops, then cbz x0 over a nop", [0x910003fd, 0xb5000060, 0xb81fc3bf, 0x14000002, 0xb81fc3a1, 0xb85fc3a0, 0xd65f03c0], true),
    ("a stale x29 after sp is pushed", "mov x29, sp; stp x1, x2, [sp, #-16]!; str x0, [x29, #8]; ldr x8, [sp, #8]; cbnz x8, 1f; ret; 1: mov x0, #1; ret", [0x910003fd, 0xa9bf0be1, 0xf90007a0, 0xf94007e8, 0xb5000048, 0xd65f03c0, 0xd2800020, 0xd65f03c0], false),
    ("a 32-bit test of a value with high bits", "mov x8, #0x100000000; cbz x0, 1f; ret; 1: cbz w8, 2f; mov x0, #1; 2: ret", [0xd2c00028, 0xb4000040, 0xd65f03c0, 0x34000048, 0xd2800020, 0xd65f03c0], true),
    ("a 32-bit move zero-extends", "mov w8, #-1; mov x9, #0xffffffff; cbz x0, 1f; ret; 1: cmp x8, x9; b.eq 2f; mov x0, #1; 2: ret", [0x12800008, 0xb2407fe9, 0xb4000040, 0xd65f03c0, 0xeb09011f, 0x54000040, 0xd2800020, 0xd65f03c0], true),
    ("a 32-bit compare of a value with high bits", "mov x8, #0x100000000; cbz x0, 1f; ret; 1: cmp w8, #0; b.eq 2f; mov x0, #1; 2: ret", [0xd2c00028, 0xb4000040, 0xd65f03c0, 0x7100011f, 0x54000040, 0xd2800020, 0xd65f03c0], true),
    ("a reload that moves sp", "str x0, [sp]; ldr x8, [sp], #8; cbnz x8, 1f; ret; 1: mov x0, #1; ret", [0xf90003e0, 0xf84087e8, 0xb5000048, 0xd65f03c0, 0xd2800020, 0xd65f03c0], false),
    ("a test of a constant", "mov x8, #0; cbz x8, 1f; nop; 1: ret", [0xd2800008, 0xb4000048, 0xd503201f, 0xd65f03c0], false),
    ("a compare of a constant", "mov x8, #0; cmp x8, #0; b.eq 1f; nop; 1: ret", [0xd2800008, 0xf100011f, 0x54000040, 0xd503201f, 0xd65f03c0], false),
    ("a bit test of an argument after the nil test", "cbz x0, 1f; ret; 1: tbnz x1, #0, 2f; ret; 2: mov x0, #1; ret", [0xb4000040, 0xd65f03c0, 0x37000041, 0xd65f03c0, 0xd2800020, 0xd65f03c0], false),
    ("a post-indexed reload beside the spill", "str x0, [sp, #8]; ldr x8, [sp], #8; cbnz x8, 1f; ret; 1: mov x0, #1; ret", [0xf90007e0, 0xf84087e8, 0xb5000048, 0xd65f03c0, 0xd2800020, 0xd65f03c0], false),
    ("a select on another condition", "cmp x0, #0; csel x0, x2, xzr, ge; ret", [0xf100001f, 0x9a9fa040, 0xd65f03c0], false),
    ("a pre-indexed reload of the spill", "str x0, [sp, #8]; ldr x8, [sp, #8]!; cbnz x8, 1f; ret; 1: mov x0, #1; ret", [0xf90007e0, 0xf8408fe8, 0xb5000048, 0xd65f03c0, 0xd2800020, 0xd65f03c0], true),
    ("more instructions than the limit", "64 nops, then cbz x0 over a nop", Array(repeating: 0xd503201f, count: 64) + [0xb4000040, 0xd503201f, 0xd65f03c0], false),
    ("just inside the limit", "62 nops, then cbz x0 over a nop", Array(repeating: 0xd503201f, count: 62) + [0xb4000040, 0xd503201f, 0xd65f03c0], true),
]

@Test func theNilPathWalk() throws {
    for body in bodies {
        let function = try #require(decoded(body.words), "\(body.name)")
        #expect(function.instructions.count == body.words.count, "\(body.name)")
        #expect(ObjCDirectEntryProof.nilReceiverReturnsZero(function) == body.proven,
                "\(body.name): \(body.assembly)")
    }
}

/// An implementation on a class another image defines opens with the
/// same nil test. A direct method belongs to a class its own image
/// defines, so this one is an IMP added at runtime and takes `_cmd`.
@Test(arguments: images)
func aNilTestOnAnotherImagesClassIsNotDirectIfPresent(image: String) async throws {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "[NSObject deForeign:of:]")
    }
    let foreign = try #require(functions.first { $0.displayName == "-[NSObject deForeign:of:]" })
    // Optimized, its entry is the direct prologue's shape exactly; the
    // class alone tells it apart. Unoptimized it retains self first.
    #expect(ObjCDirectEntryProof.nilReceiverReturnsZero(foreign) == (image == "libObjCDirectEntry.O1.dylib"))
    for text in [foreign.renderStructured(), foreign.renderPseudo()] {
        #expect(text.contains(" listed:arg0 of:arg1]"), Comment(rawValue: text))
    }
}
