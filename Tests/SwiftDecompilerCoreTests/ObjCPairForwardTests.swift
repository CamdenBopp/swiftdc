import Foundation
import Testing
@testable import SwiftDecompilerCore

/// objcpairforward.m states each body's behaviour.
private let images = ["libObjCPairForward.O0.dylib", "libObjCPairForward.O1.dylib", "libObjCPairForward.Os.dylib"]

private func bodies(in image: String) async throws -> [String: [String]]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "[FW")
    }
    return Dictionary(functions.map { ($0.displayName, [$0.renderStructured(), $0.renderPseudo()]) },
                      uniquingKeysWith: { first, _ in first })
}

private func count(_ needle: String, in text: String) -> Int { text.components(separatedBy: needle).count - 1 }

/// At -O1/-Os the two words of pairFrom: are stored together in a private
/// frame slot, whose address the following typed take: message receives.
/// The local's initialization is part of the behavior, not a dead spill.
@Test(arguments: ["libObjCPairForward.O1.dylib", "libObjCPairForward.Os.dylib"])
func aWholePairSendStoredIntoAnEscapedLocalIsShownIfPresent(image: String) async throws {
    guard let bodies = try await bodies(in: image) else { return }
    for body in try #require(bodies["-[FWBox localSend:]"]) {
        #expect(body.contains("let r0 = [self pairFrom:arg0]"), "\(image):\n\(body)")
        #expect(body.contains("let local_30 = r0"), "\(image):\n\(body)")
        #expect(body.contains("[self take:local_30]"), "\(image):\n\(body)")
        #expect(count("pairFrom:", in: body) == 1, "\(image):\n\(body)")
    }
    for name in ["localCrossed:", "localBumped:"] {
        for body in try #require(bodies["-[FWBox \(name)]"]) {
            #expect(body.contains("[self pairFrom:arg0]"), "\(image) \(name):\n\(body)")
            #expect(!body.contains("let local_30 = "), "\(image) \(name):\n\(body)")
            #expect(body.contains("[self take:local_30]"), "\(image) \(name):\n\(body)")
        }
    }
    for body in try #require(bodies["-[FWBox localOther:]"]) {
        #expect(body.contains("[self pairFrom:arg0]"), "\(image):\n\(body)")
        #expect(body.contains("[self take:local_30]"), "\(image):\n\(body)")
        #expect(!body.contains("let local_40 = "), "the send receives another local: \(image):\n\(body)")
    }
    // An ivar written between the store and the send: nothing after the
    // first write is looked at.
    for body in try #require(bodies["-[FWBox localStoreBetween:]"]) {
        #expect(body.contains("self->_tail = arg0") && body.contains("[self take:local_30]"), "\(image):\n\(body)")
        #expect(!body.contains("let local_30 = "), "\(image):\n\(body)")
    }
    // Another send between the store and the one that takes the address.
    for body in try #require(bodies["-[FWBox localLater:]"]) {
        #expect(body.contains("[self oneFrom:arg0]") && body.contains("[self take:local_30]"), "\(image):\n\(body)")
        #expect(!body.contains("let local_30 = "), "\(image):\n\(body)")
    }
    for body in try #require(bodies["-[FWBox localBranch:flag:]"]) {
        #expect(body.contains("[self pairFrom:arg0]"), "\(image):\n\(body)")
        #expect(!body.contains("let local_30 = "), "branch scope is unproven: \(image):\n\(body)")
    }
}

/// A two-word send followed by a selector-stub send was not printed at
/// all: `[self pairFrom:x]; return [self oneFrom:x];` read `return [self
/// oneFrom:arg0]` at -O1 and -Os. The second member the first send left
/// in x1 sat in the second send's `_cmd` slot, which a stub loads itself,
/// and counted as a use of the first send.
@Test(arguments: images)
func aSendBeforeASelectorStubSendIsPrintedIfPresent(image: String) async throws {
    guard let bodies = try await bodies(in: image) else { return }
    let expected = [
        "-[FWBox dropThenOne:]": ["[self pairFrom:arg0]", "return [self oneFrom:arg0]"],
        "-[FWBox mixed:]": ["[self pairFrom:arg0]", "[self pairFrom:(arg0 + 1)]"],
        "-[FWBox localSend:]": ["[self pairFrom:arg0]", "[self take:"],
        "-[FWBox passOn:]": ["[self pairFrom:arg0]", "[self takePair:"],
    ]
    for (name, lines) in expected {
        for body in try #require(bodies[name], "\(name)") {
            for line in lines { #expect(count(line, in: body) == 1, "\(image) \(name):\n\(body)") }
        }
    }
}

/// A send whose result is an argument stays nested and prints once: the
/// second argument of a C call, and the argument of a stub send.
@Test(arguments: images)
func aSendPassedAsAnArgumentStaysNestedIfPresent(image: String) async throws {
    guard let bodies = try await bodies(in: image) else { return }
    for body in try #require(bodies["-[FWBox nestedInCall:]"]) {
        #expect(body.contains("return fwTwo(arg0, [self oneFrom:arg0])"), "\(image):\n\(body)")
        #expect(count("oneFrom:", in: body) == 1, "\(image):\n\(body)")
    }
    for body in try #require(bodies["-[FWBox twice:]"]) {
        #expect(body.contains("return [self oneFrom:[self oneFrom:arg0]]"), "\(image):\n\(body)")
        #expect(count("oneFrom:", in: body) == 2, "\(image):\n\(body)")
    }
}

/// Sprint F08-e. A method that returns two longs and hands a send's
/// whole result on returns that send: both members, in order, of one
/// send proven to return two integer words. It read the bare send and
/// `return ?` at -O0 and no return at all at -O1 and -Os.
@Test(arguments: images)
func aWholeTwoWordSendResultIsReturnedIfPresent(image: String) async throws {
    guard let bodies = try await bodies(in: image) else { return }
    let expected = [
        "-[FWBox forward:]": ["return [self pairFrom:(arg0 + 6)]"],
        "-[FWBox forwardPeer:]": ["return [self->_peer pairFrom:arg0]"],
        // A call sits between the send and the return.
        "-[FWBox forwardAfter:]": ["let r0 = [self pairFrom:arg0]", "fwConsume(", "return r0"],
    ]
    for (name, lines) in expected {
        for body in try #require(bodies[name], "\(name)") {
            for line in lines { #expect(count(line, in: body) == 1, "\(image) \(name):\n\(body)") }
            #expect(count("pairFrom:", in: body) == 1, "\(image) \(name):\n\(body)")
            #expect(!body.contains("return ?"), "\(image) \(name):\n\(body)")
        }
    }
}

/// Stored whole into an ivar of two longs: `stp x0, x1, [x19, #off]` at
/// -O1 and -Os. At -O0 the two members are spilled to adjacent slots and
/// moved as one vector (`ldur q0, [sp, #8]; str q0, [x8, #0x10]`), which
/// read `self->_kept = …`.
@Test(arguments: images)
func aWholeTwoWordSendResultIsStoredIfPresent(image: String) async throws {
    guard let bodies = try await bodies(in: image) else { return }
    for body in try #require(bodies["-[FWBox keep:]"]) {
        #expect(body.contains("let r0 = [self pairFrom:arg0]") && body.contains("self->_kept = r0"),
                "\(image):\n\(body)")
    }
    for body in try #require(bodies["-[FWBox keepAndReturn:]"]) {
        #expect(body.contains("self->_kept = r0"), "\(image):\n\(body)")
    }
}

/// What is not one send's whole result in order names no send as the
/// value: a member changed, the members crossed, one member twice, the
/// members of two sends, a send of two doubles called as two longs, a
/// field that is not two longs, and a send whose result shape is not
/// proven.
@Test(arguments: images)
func aPartialOrUnprovenTwoWordResultIsNotTheWholeSendIfPresent(image: String) async throws {
    guard let bodies = try await bodies(in: image) else { return }
    for name in ["bumped:", "crossed:", "doubledSecond:", "doubledFirst:", "mixed:", "miscast:",
                 "forwardPoint:", "forwardTriple:", "forwardAny:at:", "forwardSplit:"] {
        for body in try #require(bodies["-[FWBox \(name)]"], "\(name)") {
            #expect(!body.contains("return [") && !body.contains("return r0"), "\(image) \(name):\n\(body)")
        }
    }
    for body in try #require(bodies["-[FWSub forwardInherited:]"]) {
        #expect(!body.contains("return ["), "\(image):\n\(body)")
    }
    for (name, store) in [("keepCrossed:", "self->_kept = …"), ("keepTagged:", "self->_tagged = …"),
                          ("keepPointBits:", "self->_kept = …"), ("keepBumped:", "self->_kept = …")] {
        for body in try #require(bodies["-[FWBox \(name)]"], "\(name)") {
            #expect(body.contains(store), "\(image) \(name):\n\(body)")
        }
    }
    // One member is still that member.
    for body in try #require(bodies["-[FWBox tailFirst:]"]) {
        #expect(body.contains("return [self pairFrom:(arg0 + 2)].x0"), "\(image):\n\(body)")
    }
    for body in try #require(bodies["-[FWBox keepTail:]"]) {
        #expect(body.contains("self->_tail = [self pairFrom:arg0].x1"), "\(image):\n\(body)")
    }
    for body in try #require(bodies["-[FWBox forwardOne:]"]) {
        #expect(body.contains("return [self oneFrom:(arg0 + 6)]"), "\(image):\n\(body)")
    }
}

@Test func aStructEncodingLosesItsMemberNames() {
    #expect(ObjCArgumentABI.withoutMemberNames(#"{?="a"q"b"q}"#) == "{?=qq}")
    #expect(ObjCArgumentABI.withoutMemberNames(#"{FWTagged="n"q"p"^v}"#) == "{FWTagged=q^v}")
    #expect(ObjCArgumentABI.withoutMemberNames(#"@"NSString""#) == "@")
    #expect(ObjCArgumentABI.withoutMemberNames("{?=qq}") == "{?=qq}")
}

/// Both members stored together through a raw address are the send's
/// whole result, 16 bytes at the first word: `stp x0, x1, [x19]` read
/// `mem64[arg1] = x0; mem64[arg1 + 0x8] = x1`, and `str q0, [x8]` at
/// -O0 read `mem128[arg1] = q0`, with the send a statement of its own.
@Test(arguments: images)
func aWholeTwoWordSendResultIsStoredThroughAPointerIfPresent(image: String) async throws {
    guard let bodies = try await bodies(in: image) else { return }
    for body in try #require(bodies["-[FWBox keep:into:]"]) {
        #expect(body.contains("let r0 = [self pairFrom:arg0]") && body.contains("mem128[arg1] = r0"),
                "\(image):\n\(body)")
        #expect(count("pairFrom:", in: body) == 1 && !body.contains("mem64["), "\(image):\n\(body)")
    }
    // An element of an array of pairs: the address keeps its index.
    for body in try #require(bodies["-[FWBox keep:at:into:]"]) {
        #expect(body.contains("let r0 = [self pairFrom:arg0]"), "\(image):\n\(body)")
        #expect(body.range(of: #"mem128\[\(?arg2 \+ \(arg1 << 4\)\)?\] = r0"#, options: .regularExpression) != nil,
                "\(image):\n\(body)")
    }
    for body in try #require(bodies["-[FWBox keep:second:]"]) {
        #expect(body.contains("mem128[arg1 + 0x10] = r0"), "\(image):\n\(body)")
    }
    // Crossed, one member changed, or one member alone: no whole result.
    for name in ["keepCrossed:into:", "keepBumped:into:", "keepTail:into:"] {
        for body in try #require(bodies["-[FWBox \(name)]"], "\(name)") {
            #expect(!body.contains("= r0") && !body.contains("let r0"), "\(image) \(name):\n\(body)")
        }
    }
}

/// At -O0 the pair is two `str`, one after the other (`str x0, [sp, #8];
/// str x8, [sp, #0x10]`): the same local, printed once at the second
/// store. The -O1 controls hold here too.
@Test func aPairStoredAsTwoWordsIntoAnEscapedLocalIsShownIfPresent() async throws {
    guard let bodies = try await bodies(in: "libObjCPairForward.O0.dylib") else { return }
    for body in try #require(bodies["-[FWBox localSend:]"]) {
        #expect(body.contains("let r0 = [self pairFrom:arg0]"), Comment(rawValue: body))
        #expect(count("let local_38 = r0", in: body) == 1 && body.contains("[self take:local_38]"), Comment(rawValue: body))
        #expect(count("pairFrom:", in: body) == 1, Comment(rawValue: body))
    }
    for name in ["localCrossed:", "localBumped:", "localStoreBetween:", "localLater:", "localOther:", "localBranch:flag:"] {
        for body in try #require(bodies["-[FWBox \(name)]"], "\(name)") {
            #expect(body.contains("[self pairFrom:arg0]") && !body.contains("let local_"), "\(name):\n\(body)")
        }
    }
}

/// objcpairgap.s, hand-edited assembly. `gapped:` stores the first member
/// at [sp, #0x10] and the second at [sp, #0x20], so the 16 bytes `take:`
/// receives are not the whole result. `narrow:` stores both members as
/// 32-bit words. Neither assigns the result to a local.
@Test func membersStoredApartOrNarrowedFillNoLocalIfPresent() async throws {
    let path = "Fixtures/Sample/libObjCPairGap.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "GPBox")
    }
    for (name, local) in [("gapped:", "local_50"), ("narrow:", "local_38")] {
        let function = try #require(functions.first { $0.displayName == "-[GPBox \(name)]" }, "\(name)")
        for body in [function.renderStructured(), function.renderPseudo()] {
            #expect(body.contains("[self pairFrom:arg0]") && body.contains("[self take:\(local)]"), "\(name):\n\(body)")
            #expect(!body.contains("let local_"), "\(name):\n\(body)")
        }
    }
}
