import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A call to an instance member whose receiver no layout places says so
/// (unplacedself.swift, -Onone). `a[i]` passes the index in x0 and the
/// array in x1; the call read `Swift.Array.subscript.getter(arg1)`, a
/// subscript of nothing.

private func calls(of name: String) async throws -> [String]? {
    let path = "Fixtures/Sample/libUnplacedSelf.Onone.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return nil
    }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix("UnplacedSelf.\(name)(") }, "\(name)")
    return [function.renderStructured(), function.renderPseudo()].flatMap {
        $0.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.contains("Swift.") && !$0.hasSuffix("{") && !$0.hasSuffix(":") }
    }
}

@Test func anUnplacedReceiverIsUnknownNotAbsentIfPresent() async throws {
    guard let at = try await calls(of: "at") else { return }
    #expect(at == Array(repeating: "Swift.Array.subscript.getter(self: ?, arg1)", count: 2), "\(at)")
    // A generic callee's metadata and witness table follow its formals and
    // are not printed: they do not stand for the receiver.
    let swap = try #require(try await calls(of: "swap"))
    #expect(swap == Array(repeating: "(extension in Swift):Swift.MutableCollection.swapAt(self: ?, local_40, local_48)", count: 2), "\(swap)")
}

@Test func aReceiverShownByPositionOrNotDeclaredGetsNoMarkerIfPresent() async throws {
    // A getter declares no formals: the two words shown are the String.
    guard let length = try await calls(of: "length") else { return }
    #expect(length == Array(repeating: "return Swift.String.count.getter(?, ?)", count: 2), "\(length)")
    // An initializer has no receiver.
    let zeros = try #require(try await calls(of: "zeros"))
    #expect(zeros == Array(repeating: "return Swift.Array.init(repeating:count:)(?, ?)", count: 2), "\(zeros)")
}

/// A call inside a returned expression is rendered by another path, and
/// says the same. A receiver shown by position there gets no marker.
@Test func anUnplacedReceiverIsMarkedInsideAnExpressionIfPresent() async throws {
    guard let empty = try await calls(of: "empty") else { return }
    #expect(empty == Array(repeating: "return ((extension in Swift):Swift.Collection.isEmpty.getter(self: ?) & 1)", count: 2), "\(empty)")
    let twice = try #require(try await calls(of: "twiceCount"))
    #expect(twice == Array(repeating: "return (2 * Swift.Dictionary.count.getter(arg0))", count: 2), "\(twice)")
}

/// A member that takes nothing but its receiver has no other note, and a
/// bound result is spelled by the binding's own path.
@Test func anUnplacedReceiverIsMarkedOnACallWithNothingElseIfPresent() async throws {
    guard let flip = try await calls(of: "flip") else { return }
    #expect(flip == Array(repeating: "(extension in Swift):Swift.MutableCollection< where A: Swift.BidirectionalCollection>.reverse(self: ?)", count: 2), "\(flip)")
    let pick = try #require(try await calls(of: "pick"))
    #expect(pick == Array(repeating: "let r0 = (extension in Swift):Swift.Collection.isEmpty.getter(self: ?)", count: 2), "\(pick)")
}

/// A call tested by a branch is spelled by the structured view's condition.
@Test func anUnplacedReceiverIsMarkedInAConditionIfPresent() async throws {
    let path = "Fixtures/Sample/libSwiftErrorProbe.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let text = functions.map { $0.renderStructured() }.joined(separator: "\n")
    #expect(text.contains("if (bit 0x3f of SwiftErrorProbe.Validator.limit.getter(self: ?) set) {"))
}

/// `callSelf` stays the receiver a layout placed: the unplaced one is its
/// own fact, with a `self=?` note in the listing. A placed receiver has
/// neither.
@Test func anUnplacedReceiverIsItsOwnFactIfPresent() async throws {
    let path = "Fixtures/Sample/libUnplacedSelf.Onone.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func call(_ name: String, to callee: String) throws -> Instruction {
        let function = try #require(functions.first { $0.displayName.hasPrefix("UnplacedSelf.\(name)(") }, "\(name)")
        return try #require(function.instructions.first {
            $0.controlFlow == .call && DisassembledFunction.calleeName(of: $0)?.contains(callee) == true
        }, "\(name): \(callee)")
    }
    let subscripted = try call("at", to: "Array.subscript.getter")
    #expect(subscripted.callSelf == nil && subscripted.facts.receiverUnplaced)
    #expect(subscripted.annotation?.components(separatedBy: "  ").contains("self=?") == true, "\(subscripted.annotation ?? "")")
    let bumped = try call("viaBox", to: "Box.bump")
    #expect(bumped.callSelf == "arg0" && !bumped.facts.receiverUnplaced)
    #expect(bumped.annotation?.contains("self=?") == false, "\(bumped.annotation ?? "")")
    let length = try call("length", to: "String.count.getter")
    #expect(length.callSelf == nil && !length.facts.receiverUnplaced)
}

/// The interpolation fold reads the piece an append is given, which is
/// its first argument after the builder.
@Test func anAppendsPieceIsItsFirstArgumentAfterTheReceiver() {
    #expect(DisassembledFunction.firstFormalArgument(of: "B.appendLiteral(self: ?, \"a\")") == "\"a\"")
    #expect(DisassembledFunction.firstFormalArgument(of: "B.appendLiteral(\"a\")") == "\"a\"")
    #expect(DisassembledFunction.firstFormalArgument(of: "B.appendLiteral(self: ?)") == nil)
}

/// A formal counts for the registers it takes. A closure prints as its
/// function and its context and a String as its two words: as many printed
/// arguments as that leaves none over for the receiver.
@Test func aFormalOfTwoWordsLeavesNoArgumentForTheReceiver() throws {
    // A printed name is read through the names this process demangled.
    let disassembler = Disassembler()
    let tagged = try #require(disassembler.demangle("_$sSd9FloatSelfE6taggedySiSS_SitF"))
    #expect(tagged == "(extension in FloatSelf):Swift.Double.tagged(Swift.String, Swift.Int) -> Swift.Int")
    #expect(Disassembler.receiverIsUnplaced(callee: tagged, printed: ["?", "?", "arg2"]))
    // One more than the formals' words: the receiver may be among them.
    #expect(!Disassembler.receiverIsUnplaced(callee: tagged, printed: ["?", "?", "arg2", "x3"]))
    let apply = try #require(disassembler.demangle("_$s4main3BoxV5applyyS3iXEF"))
    #expect(apply == "main.Box.apply((Swift.Int) -> Swift.Int) -> Swift.Int")
    #expect(Disassembler.receiverIsUnplaced(callee: apply, printed: ["closure", "0"]))
    #expect(!Disassembler.receiverIsUnplaced(callee: apply, printed: ["closure", "0", "arg0"]))
    // A one-word formal still counts once.
    let take = try #require(disassembler.demangle("_$s4main3BoxV4takeyS2iF"))
    #expect(Disassembler.receiverIsUnplaced(callee: take, printed: ["1"]))
    #expect(!Disassembler.receiverIsUnplaced(callee: take, printed: ["1", "arg0"]))
}
