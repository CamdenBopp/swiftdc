import Foundation
import Testing
@testable import SwiftDecompilerCore

/// objcpairargument.m states each sender's behaviour.
private let levels = ["O0", "O1", "Os"]

private func bodies(in image: String) async throws -> [String: [String]]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "[F5")
    }
    return Dictionary(functions.map { ($0.displayName, [$0.renderStructured(), $0.renderPseudo()]) },
                      uniquingKeysWith: { first, _ in first })
}

/// A struct of two longs passed by value to a typed send is its two
/// members, each the register the declaration puts it in: `mov w2, #3;
/// mov w3, #4; mov w4, #9; b objc_msgSend$take:tail:` read `[self take:?
/// tail:9]`.
@Test(arguments: levels)
func aTwoLongStructArgumentIsItsTwoMembersIfPresent(level: String) async throws {
    guard let bodies = try await bodies(in: "libObjCPairArgument.\(level).dylib") else { return }
    let expected = [
        "-[F5Typed sendSelf]": "[self take:(3, 4) tail:9]",
        "-[F5Typed sendSelfRuntime:]": "[self take:(arg0, (arg0 + 1)) tail:9]",
        "-[F5Typed sendFromArgs:b:]": "[self take:(arg0, arg1) tail:9]",
        "-[F5Sub sendInherited]": "[self take:(5, 6) tail:11]",
        "-[F5Holder sendIvar]": "[self->_typed take:(7, 8) tail:13]",
        "+[F5Typed classSend]": "[self ctake:(3, 4) tail:9]",
        // One send's two members handed on: the send is bound once.
        "-[F5Typed sendResult]": "[self take:(r0.x0, r0.x1) tail:9]",
    ]
    for (name, line) in expected {
        for body in try #require(bodies[name], "\(name)") {
            #expect(body.contains(line), "\(level) \(name):\n\(body)")
        }
    }
    for body in try #require(bodies["-[F5Typed sendResult]"]) {
        #expect(body.components(separatedBy: "[self pair]").count == 2, Comment(rawValue: body))
        #expect(body.contains("let r0 = [self pair]"), Comment(rawValue: body))
    }
}

/// What stays declined: a member loaded from memory the trace does not
/// hold, the method's own struct parameter, an HFA, two ints in one word,
/// a pointer member, a pair that spilled to the stack, and a receiver of
/// no proven class.
@Test(arguments: levels)
func otherStructArgumentsStayDeclinedIfPresent(level: String) async throws {
    guard let bodies = try await bodies(in: "libObjCPairArgument.\(level).dylib") else { return }
    let expected = [
        "-[F5Typed sendPartial:]": "[self take:? tail:9]",
        "-[F5Typed forward:]": "[self take:? tail:9]",
        "-[F5Typed sendHFA]": "[self pt:? tail:15]",
        "-[F5Typed sendSmall]": "[self small:? tail:9]",
        "-[F5Typed sendMixed:]": "[self mixed:? tail:9]",
        "-[F5Typed sendSpilled]": "[self a:1 b:2 c:3 d:4 e:5 take:? tail:8]",
        "-[F5Holder sendId:]": " take:? tail:?]",
        "-[F5Holder sendLocal:]": " take:? tail:?]",
    ]
    for (name, line) in expected {
        for body in try #require(bodies[name], "\(name)") {
            #expect(body.contains(line), "\(level) \(name):\n\(body)")
        }
    }
}

/// With a category that redeclares `take:tail:` as (double, long) no one
/// declaration applies, and every send of it declines both arguments.
@Test(arguments: levels)
func aClashingDeclarationDeclinesThePairIfPresent(level: String) async throws {
    guard let bodies = try await bodies(in: "libObjCPairArgumentClash.\(level).dylib") else { return }
    for name in ["-[F5Typed sendSelf]", "-[F5Typed sendFromArgs:b:]", "-[F5Sub sendInherited]",
                 "-[F5Holder sendIvar]", "-[F5Typed sendResult]"] {
        for body in try #require(bodies[name], "\(name)") {
            #expect(body.contains(" take:? tail:?]"), "\(level) \(name):\n\(body)")
        }
    }
    // The class-side selector has one declaration.
    for body in try #require(bodies["+[F5Typed classSend]"]) {
        #expect(body.contains("[self ctake:(3, 4) tail:9]"), Comment(rawValue: body))
    }
}

/// The layout on its own: which explicit arguments are two integer words
/// in two x registers, and the first register of each.
@Test func onlyATwoIntegerWordStructInRegistersIsPlaced() {
    func placed(_ encoding: String, _ count: Int) -> [Int: Int] {
        ObjCArgumentABI.twoWordRegisterArguments(encoding: encoding, argumentCount: count)
    }
    #expect(placed("v40@0:8{?=qq}16q32", 2) == [0: 2])
    #expect(placed("v40@0:8{_NSRange=QQ}16q32", 2) == [0: 2])
    // After a long the pair starts one register later.
    #expect(placed("v48@0:8q16{?=qq}24q40", 3) == [1: 3])
    // Two pairs, each after the one before.
    #expect(placed("v48@0:8{?=qq}16{?=qq}32", 2) == [0: 2, 1: 4])
    // x2-x6 taken: the pair needs x7 and x8, so it is on the stack.
    #expect(placed("v80@0:8q16q24q32q40q48{?=qq}56q72", 7) == [:])
    // An HFA, two ints in one word, a pointer member, one long.
    #expect(placed("v40@0:8{?=dd}16q32", 2) == [:])
    #expect(placed("v32@0:8{?=ii}16q24", 2) == [:])
    #expect(placed("v40@0:8{?=^vq}16q32", 2) == [:])
    #expect(placed("v32@0:8{?=q}16q24", 2) == [:])
}
