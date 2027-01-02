import Demangling
import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A raw identifier (SE-0451) is one name, whatever is between its
/// backticks. The demangler prints it with them and spells each space
/// U+00A0, and it may hold a comma, a bracket, a quote, a colon or a dot.
/// The text parse of a printed name read those as the name's structure:
/// ``R(`a, b`: a, k: b)`` rendered `R.init(_:_:k:)(?, ?, ?)`, three
/// arguments to a function the image does not have.

private let space = "\u{a0}"

@Test func aRawLabelIsDroppedWhole() {
    #expect(SwiftEntitySignature.droppingLabel("`a\(space)b`: Swift.Int") == "Swift.Int")
    #expect(SwiftEntitySignature.droppingLabel("`a:\(space)b`: Swift.Int") == "Swift.Int")
    #expect(SwiftEntitySignature.droppingLabel("`a,\(space)b`: Swift.Int") == "Swift.Int")
    #expect(SwiftEntitySignature.droppingLabel("`a(b`: Swift.Int") == "Swift.Int")
    #expect(SwiftEntitySignature.droppingLabel("`a)b`: (Swift.Int) -> Swift.Int") == "(Swift.Int) -> Swift.Int")
    // As before: an identifier is a label, and a type is not.
    #expect(SwiftEntitySignature.droppingLabel("größe: Swift.Int") == "Swift.Int")
    #expect(SwiftEntitySignature.droppingLabel("`1st`: Swift.Int") == "Swift.Int")
    #expect(SwiftEntitySignature.droppingLabel("Swift.Int") == "Swift.Int")
    #expect(SwiftEntitySignature.droppingLabel("(a: Swift.Int, b: Swift.Int)") == "(a: Swift.Int, b: Swift.Int)")
    #expect(SwiftEntitySignature.droppingLabel("[Swift.String : Swift.Int]") == "[Swift.String : Swift.Int]")
}

@Test func aRawIdentifierIsOneTokenOfAnArgumentList() {
    func split(_ text: String) -> [String] { DisassembledFunction.splitTopLevelArguments(Substring(text)) }
    #expect(split("`a,\(space)b`: Swift.Int, k: Swift.Int") == ["`a,\(space)b`: Swift.Int", "k: Swift.Int"])
    #expect(split("`a(b`: Swift.Int, k: Swift.Int") == ["`a(b`: Swift.Int", "k: Swift.Int"])
    #expect(split("`a)b`: Swift.Int, k: Swift.Int") == ["`a)b`: Swift.Int", "k: Swift.Int"])
    #expect(split("`a<b`: Swift.Int, k: Swift.Int") == ["`a<b`: Swift.Int", "k: Swift.Int"])
    #expect(split("`a[b`: Swift.Int, k: Swift.Int") == ["`a[b`: Swift.Int", "k: Swift.Int"])
    #expect(split("`a\"b`: Swift.Int, k: Swift.Int") == ["`a\"b`: Swift.Int", "k: Swift.Int"])
    // Two raw labels: the first one's closing backtick ends it.
    #expect(split("`a,b`: Swift.Int, `c,d`: Swift.Int") == ["`a,b`: Swift.Int", "`c,d`: Swift.Int"])
    // A backtick in a string literal is the literal's, and a quote in a
    // raw identifier is the identifier's.
    #expect(split("\"a`b\", c, \"d`e\"") == ["\"a`b\"", "c", "\"d`e\""])
    #expect(split("f(`a\"b`: x), \"c,d\"") == ["f(`a\"b`: x)", "\"c,d\""])
    // An identifier that never closes hides what follows it, as a literal
    // that never closes does: nothing is split out of it.
    #expect(split("`a, b") == ["`a, b"])
}

@Test func aRawIdentifierHidesNoArrowAndOpensNoNesting() throws {
    for label in ["`a(b`", "`a)b`", "`a<b`", "`a[b`", "`a]b`", "`a>b`"] {
        let name = "M.R.init(\(label): Swift.Int, k: Swift.Int) -> M.R"
        let arrow = try #require(DisassembledFunction.topLevelRange(of: " -> ", in: name), "\(label)")
        #expect(name[arrow.upperBound...] == "M.R")
        let list = try #require(DisassembledFunction.outermostArgumentListRange(of: String(name[..<arrow.lowerBound])))
        #expect(name[list] == "\(label): Swift.Int, k: Swift.Int")
        let signature = try #require(DisassembledFunction.textSignature(name), "\(label)")
        #expect(signature.head == "M.R.init(\(label): Swift.Int, k: Swift.Int)")
        #expect(signature.result == "M.R")
    }
    // The needle is found only outside the identifier.
    let name = "M.`a -> b`(Swift.Int) -> Swift.Int"
    let arrow = try #require(DisassembledFunction.topLevelRange(of: " -> ", in: name))
    #expect(name[arrow.upperBound...] == "Swift.Int")
}

@Test func aCalleeKeepsARawLabelAndEveryLabelAfterIt() {
    func callee(_ label: String) -> String {
        DisassembledFunction.strippedCallee("M.R.init(\(label): Swift.Int, k: Swift.Int) -> M.R")
    }
    #expect(callee("`a,\(space)b`") == "M.R.init(`a,\(space)b`:k:)")
    #expect(callee("`a:\(space)b`") == "M.R.init(`a:\(space)b`:k:)")
    #expect(callee("`a(b`") == "M.R.init(`a(b`:k:)")
    #expect(callee("`a)b`") == "M.R.init(`a)b`:k:)")
    #expect(callee("`a<b`") == "M.R.init(`a<b`:k:)")
    #expect(callee("`a[b`") == "M.R.init(`a[b`:k:)")
    #expect(callee("`a\"b`") == "M.R.init(`a\"b`:k:)")
    // The function's own name, raw, with a raw label.
    #expect(DisassembledFunction.strippedCallee("M.`f(g`(_: Swift.Int, `h,i.j`: Swift.Int) -> Swift.Int")
        == "M.`f(g`(_:`h,i.j`:)")
    #expect(DisassembledFunction.strippedCallee(
        "function signature specialization <Arg[2] = Dead> of M.R.init(`a)b`: Swift.Int, k: Swift.Int) -> M.R")
        == "function signature specialization <Arg[2] = Dead> of M.R.init(`a)b`:k:)")
}

/// The tree and the text parse name the same formals for each of the
/// fixture's symbols: the names are the toolchain's, demangled here.
@Test func theTreeAndTheTextAgreeOnARawLabelsFormals() throws {
    let initializers = [
        "$s8LabelRaw1RV0015ab_BcaDDIBtnhae1kACSi_SitcfC": "`a,\(space)b`",
        "$s8LabelRaw1RV0015ab_BcaJIIBtnfae1kACSi_SitcfC": "`a:\(space)b`",
        "$s8LabelRaw1RV0010ab_fhJkEgd1kACSi_SitcfC": "`a(b`",
        "$s8LabelRaw1RV0010ab_ihJkAgd1kACSi_SitcfC": "`a)b`",
        "$s8LabelRaw1RV0010ab_EiJkoed1kACSi_SitcfC": "`a<b`",
        "$s8LabelRaw1RV0010ab_slJksad1kACSi_SitcfC": "`a[b`",
        "$s8LabelRaw1RV0010ab_wgJkwhd1kACSi_SitcfC": "`a\"b`",
        "$s12LabelUnicode1UV0013ab_BcaAEACtdaACSi_tcfC": "`a\(space)b`",
    ]
    for (mangled, label) in initializers.sorted(by: { $0.key < $1.key }) {
        let node = try demangleAsNode(mangled)
        let printed = node.print(using: .default)
        #expect(printed.contains("init(\(label): Swift.Int"), Comment(rawValue: printed))
        let tree = try #require(SwiftEntitySignature.read(global: node))
        #expect(tree.kind == .allocator)
        let formals = try #require(tree.formals)
        #expect(formals.allSatisfy { $0 == "Swift.Int" }, Comment(rawValue: "\(formals)"))
        #expect(tree.textDisagreements(printed: printed) == [], Comment(rawValue: printed))
    }
    let node = try demangleAsNode("$s8LabelRaw0010fg_fhJkEgd_0014hij_IjEplaABafS2i_SitF")
    let printed = node.print(using: .default)
    #expect(printed == "LabelRaw.`f(g`(_: Swift.Int, `h,i.j`: Swift.Int) -> Swift.Int")
    let tree = try #require(SwiftEntitySignature.read(global: node))
    #expect(tree.formals == ["Swift.Int", "Swift.Int"])
    #expect(tree.textDisagreements(printed: printed) == [])
}

@Test func aCallThroughARawLabelKeepsItsNameAndItsTwoArgumentsIfPresent() async throws {
    let labels = ["`a,\(space)b`", "`a(b`", "`a)b`", "`a:\(space)b`", "`a\"b`", "`a<b`", "`a[b`"]
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libLabelRaw.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        for flat in [false, true] {
            let text = functions.map { flat ? $0.renderPseudo() : $0.renderStructured() }.joined(separator: "\n")
            for label in labels {
                #expect(text.contains("LabelRaw.R.init(\(label):k:)(arg0, arg1)"), Comment(rawValue: "\(level) \(label)\n\(text)"))
            }
            #expect(text.contains("LabelRaw.`f(g`(_:`h,i.j`:)(arg0, arg1)"), Comment(rawValue: "\(level)\n\(text)"))
            // The comma's three parameters, the quote's lost `k:`, and a
            // name left with its whole signature.
            #expect(!text.contains("init(_:_:k:)"), Comment(rawValue: text))
            #expect(!text.contains("init(`a\"b`:)("), Comment(rawValue: text))
            #expect(!text.contains(" -> LabelRaw.R("), Comment(rawValue: text))
            #expect(!text.contains(" -> Swift.Int("), Comment(rawValue: text))
        }
    }
}
