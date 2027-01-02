import Darwin
import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A class method called on a receiver that is not the function's own self
/// goes through the slot the receiver's declared class gives the method:
/// `ldr x8, [x0]; ldr x8, [x8, #0x60]; mov x20, x0; blr x8`. The slot proves
/// the method and not the code: `onParameter(_ a: Animal) { a.sound() &+ 1 }`
/// read `return (VirtualReceiver.Animal.sound(self: arg0) + 1)`, the
/// spelling of a `bl` to Animal.sound's body (which returns 1), and returns
/// 3 for a Dog.

private let virtualReceiverLevels = ["Onone", "O", "Osize"]

private func virtualCall(_ callee: String, receiver: String) -> Instruction {
    var facts = Instruction.Facts()
    facts.isVirtualDispatch = true
    return Instruction(
        address: 0x1000, text: "blr x8", annotation: "→ \(callee)", controlFlow: .call,
        branchTarget: 0x2000, callSelf: receiver, facts: facts)
}

@Test func aVirtualDispatchIsARoleOfItsCallee() {
    var facts = Instruction.Facts()
    #expect(facts.calleeRole == nil)
    facts.isVirtualDispatch = true
    #expect(facts.calleeRole == "virtual ")
    // The two roles a replacement has come first: neither is a vtable call.
    facts.currentReplacement = true
    #expect(facts.calleeRole == "replacement of ")
    facts.previousImplementation = true
    #expect(facts.calleeRole == "previous implementation of ")
}

@Test func aVirtualCallSaysSoInTheListingAndTheStatement() {
    let call = virtualCall("M.Base.v() -> Swift.Int", receiver: "arg0")
    #expect(DisassembledFunction.namingCalleeRole(in: call.annotation, of: call) == "→ virtual M.Base.v() -> Swift.Int")
    #expect(DisassembledFunction.pseudoStatement(of: call, hideRuntime: true) == "virtual M.Base.v(self: arg0)")
    // The same instruction without the fact is the direct call's spelling.
    let direct = Instruction(
        address: 0x1000, text: "bl 0x2000", annotation: "→ M.Base.v() -> Swift.Int", controlFlow: .call,
        branchTarget: 0x2000, callSelf: "arg0")
    #expect(DisassembledFunction.namingCalleeRole(in: direct.annotation, of: direct) == "→ M.Base.v() -> Swift.Int")
    #expect(DisassembledFunction.pseudoStatement(of: direct, hideRuntime: true) == "M.Base.v(self: arg0)")
}

/// The oracle: each entry runs Dog's override through the slot Animal
/// declares. Read as calls to Animal's bodies, the first five renders gave
/// 2, 6, 2, 2 and 2.
@Test func virtualReceiverCallsRunTheOverrideIfPresent() throws {
    for level in virtualReceiverLevels {
        let path = "Fixtures/Sample/libVirtualReceiver.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let library = try #require(dlopen(path, RTLD_NOW | RTLD_LOCAL), Comment(rawValue: String(cString: dlerror())))
        defer { dlclose(library) }
        typealias Entry = @convention(c) () -> Int
        for (name, expected) in [("parameter", 3), ("argument", 11), ("field", 3), ("held", 3), ("result", 3),
                                 ("marked", 9), ("parent", 2), ("own", 3)] {
            let entry = try #require(dlsym(library, "virtual_receiver_\(name)"))
            #expect(unsafeBitCast(entry, to: Entry.self)() == expected, "\(path): \(name)")
        }
    }
}

@Test func aSlotCallOnAReceiverThatIsNotSelfReadsVirtualIfPresent() async throws {
    for level in virtualReceiverLevels {
        let path = "Fixtures/Sample/libVirtualReceiver.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String, flat: Bool) throws -> String {
            let function = try #require(
                functions.first { $0.demangledName?.hasPrefix("VirtualReceiver.\(name)(") == true }, "\(path) \(name)")
            // Without the header, which spells the parameter's type.
            let text = flat ? function.renderPseudo() : function.renderStructured()
            return text.split(separator: "\n").dropFirst().joined(separator: "\n")
        }
        for flat in [false, true] {
            // A parameter, with and without a formal: the same at every level.
            let parameter = try body("onParameter", flat: flat)
            #expect(
                parameter.contains("return (virtual VirtualReceiver.Animal.sound(self: arg0) + 1)"),
                Comment(rawValue: "\(path): \(parameter)"))
            let argument = try body("withArgument", flat: flat)
            #expect(
                argument.contains("return (virtual VirtualReceiver.Animal.scaled(self: arg0, arg1) + 1)"),
                Comment(rawValue: "\(path): \(argument)"))
            // A call's result, and a call whose own result is nothing.
            let result = try body("onResult", flat: flat)
            #expect(
                result.contains("let r1 = virtual VirtualReceiver.Animal.sound(self: r0)"),
                Comment(rawValue: "\(path): \(result)"))
            let marked = try body("marked", flat: flat)
            #expect(marked.contains("virtual VirtualReceiver.Animal.mark(self: arg0)"), Comment(rawValue: "\(path): \(marked)"))
            // What `mark` stored is the override's to say: the field is read.
            #expect(marked.contains("return arg0.legs"), Comment(rawValue: "\(path): \(marked)"))
            // A field of self and a field of a parameter. At -Osize both
            // loads are in an outlined fragment and the call is not named.
            if level != "Osize" {
                let field = try body("Kennel.heard", flat: flat)
                #expect(
                    field.contains("virtual VirtualReceiver.Animal.sound(self: self.resident)"),
                    Comment(rawValue: "\(path): \(field)"))
                let held = try body("inKennel", flat: flat)
                #expect(
                    held.contains("virtual VirtualReceiver.Animal.sound(self: arg0.resident)"),
                    Comment(rawValue: "\(path): \(held)"))
            }
            // No slot call is left with the direct call's spelling.
            for name in ["onParameter", "withArgument", "onResult", "marked", "Kennel.heard", "inKennel"] {
                let text = try body(name, flat: flat)
                #expect(
                    !text.replacingOccurrences(of: "virtual VirtualReceiver.Animal.", with: "")
                        .contains("VirtualReceiver.Animal."),
                    Comment(rawValue: "\(path) \(name): \(text)"))
            }
            // `super.sound()` is a `bl` to Animal.sound: the one direct
            // call, and it keeps the bare name. At -O and -Osize `parent`
            // is folded with another symbol and has no name to find.
            if level == "Onone" {
                let parent = try body("Dog.parent", flat: flat)
                #expect(parent.contains("let r0 = VirtualReceiver.Animal.sound(self: ?)"), Comment(rawValue: parent))
                #expect(!parent.contains("virtual "), Comment(rawValue: parent))
            }
        }
        // The fact is on exactly the `blr`s: no `bl` carries it.
        let marked = functions.flatMap(\.instructions).filter(\.facts.isVirtualDispatch)
        #expect(marked.count == ["Onone": 8, "O": 6, "Osize": 4][level], "\(path): \(marked.map(\.address))")
        #expect(marked.allSatisfy { $0.text.hasPrefix("blr") }, "\(path)")
    }
}
