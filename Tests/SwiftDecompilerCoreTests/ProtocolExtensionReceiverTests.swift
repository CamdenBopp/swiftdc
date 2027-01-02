import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A protocol extension's member takes `self`, of the generic type Self,
/// by address in x20. Its call is laid out by position, and a list that
/// showed more values than the formals take was read as holding the
/// receiver: `t.extGen(u, k)` read `Src.extGen<A where A1: Aux>(local_40,
/// (arg1 + 43), type metadata for A, type metadata for One, ?, 0x4010)`,
/// two formals and four hidden generic words and no receiver.

private func signature(_ mangled: String) throws -> SwiftEntitySignature {
    try #require(SwiftEntitySignature.of(mangled: mangled))
}

@Test func aProtocolExtensionsMemberTakesSelfAsProtocolSelf() throws {
    // (extension in ProtoExtSelf):ProtoExtSelf.Src.extPair(Swift.Int) -> (A, A)
    let pair = try signature("$s12ProtoExtSelf3SrcPAAE7extPairyx_xtSiF")
    #expect(pair.extendsProtocol && pair.takesSelfAsProtocolSelf && pair.isInstanceMember)
    // (extension in Swift):Swift.Sequence.enumerated() -> Swift.EnumeratedSequence<A>
    let enumerated = try signature("$sSTsE10enumerateds18EnumeratedSequenceVyxGyF")
    #expect(enumerated.extendsProtocol && enumerated.takesSelfAsProtocolSelf)
}

@Test func aConstrainedProtocolExtensionProvesNoProtocolSelf() throws {
    // (extension in Gq):Gq.P< where A: AnyObject>.extObj(Swift.Int) -> Swift.Int:
    // a `where` clause may also be `Self == Int`, a `self` in x0.
    let object = try signature("$s2Gq1PPAARlzCrlE6extObjyS2iF")
    #expect(object.extendsProtocol && object.isConstrainedExtension)
    #expect(!object.takesSelfAsProtocolSelf)
}

@Test func anExtensionOfANominalTypeExtendsNoProtocol() throws {
    // (extension in Gq):Gq.H<A where A: Gq.Q>.cq(Swift.Int) -> Swift.Int
    let constrained = try signature("$s2Gq1HVA2A1QRzlE2cqyS2iF")
    #expect(!constrained.extendsProtocol && !constrained.takesSelfAsProtocolSelf)
    // (extension in FloatSelf):Swift.Double.tagged(Swift.String, Swift.Int) -> Swift.Int
    let tagged = try signature("$sSd9FloatSelfE6taggedySiSS_SitF")
    #expect(!tagged.extendsProtocol && !tagged.takesSelfAsProtocolSelf)
    // main.C.f(Swift.Int) throws -> Swift.Int: no extension at all.
    let method = try signature("$s4main1CC1fyS2iKF")
    #expect(!method.extendsProtocol)
}

@Test func aProtocolExtensionMembersReceiverIsUnplacedWhateverIsPrinted() throws {
    // A printed name is read through the names this process demangled.
    let disassembler = Disassembler()
    let gen = try #require(disassembler.demangle("_$s12ProtoExtSelf3SrcPAAE6extGenySiqd___SitAA3AuxRd__lF"))
    #expect(gen == "(extension in ProtoExtSelf):ProtoExtSelf.Src.extGen<A where A1: ProtoExtSelf.Aux>(A1, Swift.Int) -> Swift.Int")
    // Two formals, six values: none of them is the receiver.
    let six = ["local_40", "(arg1 + 43)", "type metadata for A", "type metadata for ProtoExtSelf.One", "?", "0x4010"]
    #expect(Disassembler.receiverIsUnplaced(callee: gen, printed: six))
    #expect(Disassembler.receiverIsUnplaced(callee: gen, printed: ["local_40", "(arg1 + 43)"]))
    // An open list too: `…` stands for arguments, and the receiver is none.
    #expect(Disassembler.receiverIsUnplaced(callee: gen, printed: ["?", "?", "?", "?", "…"]))
    let pair = try #require(disassembler.demangle("_$s12ProtoExtSelf3SrcPAAE7extPairyx_xtSiF"))
    #expect(Disassembler.receiverIsUnplaced(callee: pair, printed: ["buffer1", "buffer0", "(arg1 + 41)"]))
}

@Test func onlyAnUnconstrainedProtocolExtensionsInstanceMemberIsUnplacedThisWay() throws {
    let disassembler = Disassembler()
    // A static member takes the metatype, not an instance.
    let stat = try #require(disassembler.demangle("_$s2Gq1PPAAE9extStaticyS2iFZ"))
    #expect(!Disassembler.receiverIsUnplaced(callee: stat, printed: ["(arg1 + 44)", "?", "?"]))
    // A specialization's Self is concrete: its words may be in the list.
    let specialized = try #require(disassembler.demangle("_$s2Gq1PPAAE3extyS2iFAA1SV_Tg5"))
    #expect(specialized == "generic specialization <Gq.S> of (extension in Gq):Gq.P.ext(Swift.Int) -> Swift.Int")
    #expect(!Disassembler.receiverIsUnplaced(callee: specialized, printed: ["(arg1 + 40)", "arg0.v"]))
    // A constrained protocol extension and a value type's extension keep
    // the count: one more value than the formals take may be the receiver.
    let object = try #require(disassembler.demangle("_$s2Gq1PPAARlzCrlE6extObjyS2iF"))
    #expect(!Disassembler.receiverIsUnplaced(callee: object, printed: ["(arg1 + 53)", "arg0"]))
    let tagged = try #require(disassembler.demangle("_$sSd9FloatSelfE6taggedySiSS_SitF"))
    #expect(!Disassembler.receiverIsUnplaced(callee: tagged, printed: ["?", "?", "arg2", "x3"]))
}

@Test func aProtocolExtensionMemberCallShowsItsReceiverIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libProtoExtSelf.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String, flat: Bool) throws -> String {
            let function = try #require(functions.first { $0.demangledName?.hasPrefix("ProtoExtSelf.\(name)") == true })
            return flat ? function.renderPseudo() : function.renderStructured()
        }
        for flat in [false, true] {
            // Two formals and four generic words, the receiver in x20.
            let gen = try body("useGen<", flat: flat)
            #expect(
                gen.contains(
                    "Src.extGen<A where A1: ProtoExtSelf.Aux>(self: ?, local_\(level == "Onone" ? "40" : "28"), (arg1 + 43), type metadata for A, type metadata for ProtoExtSelf.One, ?, 0x4010)"),
                Comment(rawValue: gen))
            // A member that returns indirectly has its list declined, so
            // it already read as a call with a receiver, and still does.
            let pair = try body("usePair<", flat: flat)
            #expect(pair.contains("Src.extPair(self: ?, …)"), Comment(rawValue: pair))
            let pairInt = try body("usePairInt<", flat: flat)
            #expect(pairInt.contains("Src.extPairInt(self: ?, …)"), Comment(rawValue: pairInt))
            // The opened existential's payload is the receiver, moved to
            // x20 before each call. Its `extGen` shows six values at
            // -Onone and seven at -O and -Osize, and none is the receiver.
            let any = try body("useAny(", flat: flat)
            #expect(any.contains("Src.extPairInt(self: ?, …)"), Comment(rawValue: any))
            #expect(
                any.contains("Src.extGen<A where A1: ProtoExtSelf.Aux>(self: ?, local_"), Comment(rawValue: any))
            #expect(
                any.contains(level == "Onone"
                    ? "(self: ?, local_60, ?, ?, type metadata for ProtoExtSelf.One, ?, 0x4010)"
                    : "(self: ?, local_58, (arg1 + 52), ?, type metadata for ProtoExtSelf.One, ?, 0x4010, "),
                Comment(rawValue: any))
            // No call to a member of the extension is left without one.
            for text in [gen, pair, pairInt, any] {
                for line in text.split(separator: "\n") where line.contains("ProtoExtSelf.Src.ext") {
                    #expect(line.contains("(self: "), Comment(rawValue: String(line)))
                }
            }
        }
    }
}
