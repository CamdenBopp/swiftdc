import Testing
import Foundation
import Demangling
@testable import SwiftDecompilerCore

/// `SwiftEntitySignature` reads a symbol's kind, context, formals, result
/// and effects from the demangler's tree. Each case is a mangled name the
/// toolchain emits, with what `swift-demangle` prints for it.
struct EntitySignatureTests {
    private func signature(_ mangled: String) throws -> SwiftEntitySignature {
        try #require(SwiftEntitySignature.of(mangled: mangled))
    }

    /// `main.C.f(Swift.Int) throws -> Swift.Int`: the `throws` after the
    /// list is an effect, and the context is the class.
    @Test func aThrowingMethodKeepsItsContextAndFormals() throws {
        let s = try signature("$s4main1CC1fyS2iKF")
        #expect(s.kind == .function)
        #expect(s.contextType == "main.C")
        #expect(s.isInstanceMember)
        #expect(s.formals == ["Swift.Int"])
        #expect(s.result == "Swift.Int")
        #expect(s.isThrowing && !s.isAsync && s.thrownType == nil)
    }

    /// `main.Grid.subscript.setter : (Swift.Int) -> Swift.Int`: the printed
    /// type is the subscript's. The setter takes the element first, then the
    /// index, and returns nothing.
    @Test func aSubscriptSetterTakesItsNewValueFirst() throws {
        let s = try signature("$s4main4GridVyS2icis")
        #expect(s.kind == .subscriptSetter)
        #expect(s.contextType == "main.Grid")
        #expect(s.formals == ["Swift.Int", "Swift.Int"])
        #expect(s.result == "()")
    }

    /// `static (extension in Swift):Swift.Task< where B == Swift.Never>
    /// .isCancelled.getter : Swift.Bool`: a static getter of a constrained
    /// extension takes nothing.
    @Test func aConstrainedExtensionGetterTakesNothing() throws {
        let s = try signature("$sScTss5NeverORs_rlE11isCancelledSbvgZ")
        #expect(s.kind == .getter)
        #expect(s.isStatic && !s.isInstanceMember)
        #expect(s.contextType == "Swift.Task")
        #expect(s.isConstrainedExtension)
        #expect(s.formals == [])
        #expect(s.result == "Swift.Bool")
    }

    /// `closure #1 () -> Swift.Int in ClassParam.makeClosure(ClassParam.Holder)
    /// -> () -> Swift.Int`: the closure's result is its own Int, and its
    /// forwarder declares the same.
    @Test func aClosureResultIsItsOwn() throws {
        let closure = try signature("$s10ClassParam11makeClosureySiycAA6HolderCFSiycfU_")
        #expect(closure.kind == .explicitClosure)
        #expect(closure.formals == [])
        #expect(closure.result == "Swift.Int" && !closure.resultIsFunctionType)
        #expect(closure.contextType == nil && !closure.isInstanceMember)
        let forwarder = try signature("$s10ClassParam11makeClosureySiycAA6HolderCFSiycfU_TA")
        #expect(forwarder.kind == .explicitClosure)
        #expect(forwarder.wrappers == .partialApplyForwarder)
        #expect(forwarder.result == "Swift.Int")
    }

    /// The enclosing function returns a closure: two words.
    @Test func aFunctionTypedResultIsMarked() throws {
        let s = try signature("$s10ClassParam11makeClosureySiycAA6HolderCF")
        #expect(s.result == "() -> Swift.Int" && s.resultIsFunctionType)
        #expect(s.formals == ["ClassParam.Holder"])
    }

    /// A protocol witness reads its requirement, and is no instance member
    /// by its name.
    @Test func aWitnessReadsItsRequirement() throws {
        let s = try signature("$s10AsyncPlain4BankCScAAAScA15unownedExecutorScevgTW")
        #expect(s.kind == .getter)
        #expect(s.wrappers == .protocolWitness)
        #expect(s.contextType == "Swift.Actor")
        #expect(s.result == "Swift.UnownedSerialExecutor")
        #expect(!s.isInstanceMember)
    }

    /// A modify coroutine's resume funclet is other code than the accessor.
    @Test func aSuffixIsAWrapper() throws {
        let s = try signature("$s10AccessTwin5MeterC1nSivM.resume.0")
        #expect(s.kind == .modify && s.wrappers == .suffix)
        #expect(!s.isInstanceMember)
        #expect(s.result == nil)
    }

    /// Descriptors name no entity this reads. A metadata accessor is code
    /// with no function type of its own (LocalTypeWitnessTests).
    @Test func metadataHasNoSignature() {
        let accessor = SwiftEntitySignature.of(mangled: "$s10AccessTwin5MeterCMa")
        #expect(accessor?.kind == .other && accessor?.declaresCallSignature == false)
        #expect(SwiftEntitySignature.of(mangled: "$s10AccessTwin5MeterCMn") == nil)
        #expect(SwiftEntitySignature.of(mangled: "not mangled") == nil)
    }

    /// A printed name reaches its tree only through the mangled name it was
    /// printed from, and two mangled names printing the same text with
    /// different signatures reach neither.
    @Test func thePrintedNameBridgeDeclinesAConflict() throws {
        let bridge = PrintedNameBridge()
        bridge.register(mangled: "$s4main1CC1fyS2iKF", printed: "T")
        #expect(bridge.mangledNames(printing: "T") == ["$s4main1CC1fyS2iKF"])
        bridge.register(mangled: "$s4main1CC1fyS2iKF", printed: "T")
        #expect(bridge.mangledNames(printing: "T") == ["$s4main1CC1fyS2iKF"])
        bridge.register(mangled: "$s4main4GridVyS2icis", printed: "T")
        #expect(bridge.mangledNames(printing: "T") == ["$s4main1CC1fyS2iKF", "$s4main4GridVyS2icis"])

        // Through the shared bridge, as `Disassembler.demangle` fills it.
        let disassembler = Disassembler()
        let printed = try #require(disassembler.demangle("_$s4main1CC1fyS2iKF"))
        #expect(printed == "main.C.f(Swift.Int) throws -> Swift.Int")
        #expect(SwiftEntitySignature.of(printed: printed) == SwiftEntitySignature.of(mangled: "$s4main1CC1fyS2iKF"))
        #expect(SwiftEntitySignature.of(printed: "main.C.f(Swift.Int) throws -> Swift.Never") == nil)
    }

    /// A deallocator declares no function type. The name of a local
    /// class's prints its enclosing function's arrow, `__deallocating_deinit
    /// in Local #1 in EntitySignature.makeLocal() -> Swift.AnyObject`, and
    /// read as its signature it claimed `return ?` after
    /// `swift_deallocClassInstance` (entitysignature.swift, -Onone).
    @Test func aLocalDeallocatorReturnsNothingIfPresent() async throws {
        let path = "Fixtures/Sample/libEntitySignature.Onone.dylib"
        guard FileManager.default.fileExists(atPath: path) else { return }
        let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
        let deallocator = try #require(functions.first {
            $0.displayName.hasPrefix("__deallocating_deinit in Local #1 in EntitySignature.makeLocal()")
        })
        let text = deallocator.renderStructured()
        #expect(text.contains("swift_deallocClassInstance("), Comment(rawValue: text))
        #expect(!text.contains("return"), Comment(rawValue: text))
        let name = try #require(deallocator.demangledName)
        #expect(DisassembledFunction.textSignature(name)?.result == "Swift.AnyObject")
        #expect(DisassembledFunction.splitSignature(name) == nil)
    }

    /// The result and effects come from the tree: a local class's
    /// allocator returns the local type, which the text cut at its ` in `.
    /// A suffixed piece (`.cold.1`) is other code than the entity, and
    /// keeps the text's answer.
    @Test func aSignatureTakesTheTreesResult() throws {
        let disassembler = Disassembler()
        let allocator = try #require(disassembler.demangle("$s15EntitySignature9makeLocalyXlyF0D0L_CADycfC"))
        #expect(DisassembledFunction.textSignature(allocator)?.result == "Local #1")
        #expect(DisassembledFunction.splitSignature(allocator)?.result
            == "Local #1 in EntitySignature.makeLocal() -> Swift.AnyObject")
        let cold = try #require(disassembler.demangle("$s4main1CC1fyS2iKF.cold.1"))
        #expect(DisassembledFunction.splitSignature(cold)?.result != "Swift.Int")
        #expect(DisassembledFunction.splitSignature(cold)?.result == DisassembledFunction.textSignature(cold)?.result)
    }

    /// The bridge declines a printed name two mangled names state
    /// different signatures for, and reads one they agree on.
    @Test func theBridgeReadsOnlyAnAgreedSignature() {
        let bridge = PrintedNameBridge()
        bridge.register(mangled: "$s4main1CC1fyS2iKF", printed: "T")
        #expect(bridge.signature(printing: "T") == SwiftEntitySignature.of(mangled: "$s4main1CC1fyS2iKF"))
        bridge.register(mangled: "$s4main4GridVyS2icis", printed: "T")
        #expect(bridge.signature(printing: "T") == nil)
        #expect(bridge.signature(printing: "U") == nil)
    }

    /// A final class's methods take self in x20. The receiver type came
    /// from the printed name, where `withdraw(Swift.Int) throws -> Swift.Int`
    /// kept its `throws` past `stripSignature`: no type was found, and
    /// `self.balance -= amount` read `mem64[x20 + 0x10] = x0` (-O) or
    /// `mem64[x9 + 0x10] = x8` (-Onone) (entitysignature.swift).
    @Test(arguments: ["Onone", "O"])
    func aThrowingMethodSeedsItsSelfIfPresent(level: String) async throws {
        let path = "Fixtures/Sample/libEntitySignature.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else { return }
        let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
        let text = try #require(functions.first {
            $0.displayName == "EntitySignature.Account.withdraw(Swift.Int) throws -> Swift.Int"
        }).renderStructured()
        #expect(text.contains("if (self.balance >= arg0)"), Comment(rawValue: text))
        #expect(text.contains("self.balance -= arg0"), Comment(rawValue: text))
    }

    /// The receiver type of a member, from its context in the tree. A
    /// merged function is one body for members of perhaps several types,
    /// and a specialization or a thunk binds x20 its own way.
    @Test func aMembersSelfTypeIsItsContext() throws {
        let disassembler = Disassembler()
        func named(_ mangled: String) throws -> String { try #require(disassembler.demangle(mangled)) }
        let throwing = try named("$s4main1CC1fyS2iKF")
        #expect(Disassembler.qualifiedSelfTypeFromDemangledName(throwing) == "main.C")
        #expect(Disassembler.selfTypeFromDemangledName(throwing) == "C")
        // The merged function of the same method.
        let merged = try named("$s4main1CC1fyS2iKFTm")
        #expect(merged.hasPrefix("merged "))
        #expect(Disassembler.qualifiedSelfTypeFromDemangledName(merged) == nil)
        // A static member's x20 is the metatype.
        let isCancelled = try named("$sScTss5NeverORs_rlE11isCancelledSbvgZ")
        #expect(Disassembler.selfTypeFromDemangledName(isCancelled) == nil)
        // A closure has no receiver, whatever its enclosing function's.
        let closure = try named("$s10ClassParam11makeClosureySiycAA6HolderCFSiycfU_")
        #expect(Disassembler.selfTypeFromDemangledName(closure) == nil)
        // A free function answers the module, as the printed parse does,
        // so the answer never depends on whether the name has a tree.
        let free = try named("$s6sample3runyyF")
        #expect(Disassembler.selfTypeFromDemangledName(free) == "sample")
        #expect(Disassembler.qualifiedSelfTypeFromDemangledName(free) == nil)
    }

    /// Which getters take nothing in x0-x7, from the tree: a static,
    /// global or class instance property's, or any through its dispatch
    /// thunk. A `$` projected value's name failed the printed-name
    /// identifier test, and so did an extension's module and clause.
    @Test func aGetterTakesNothingByItsTree() throws {
        let disassembler = Disassembler()
        let classes = ClassTypeIndex(qualifiedClassNames: ["Q.Box"])
        func takesNothing(_ mangled: String) throws -> Bool {
            Disassembler.getterTakesNoArguments(try #require(disassembler.demangle(mangled)), classTypeIndex: classes)
        }
        // `static Q.Settings.$level.getter : Swift.Int`
        let projected = try #require(disassembler.demangle("$s1Q8SettingsO6$levelSivgZ"))
        #expect(try takesNothing("$s1Q8SettingsO6$levelSivgZ"))
        #expect(SwiftEntitySignature.of(printed: projected)?.isStatic == true)
        #expect(try takesNothing("$sScTss5NeverORs_rlE11isCancelledSbvgZ"))
        #expect(try takesNothing("$sScA15unownedExecutorScevgTj"))   // dispatch thunk
        #expect(try takesNothing("$s1M1xSivg"))                      // a global
        #expect(try takesNothing("$s1Q3BoxC1vSivg"))                 // a class instance property
        #expect(try !takesNothing("$s1Q2PtV1xSivg"))                 // a struct's: self in x0
        #expect(try !takesNothing("$s4main4GridVyS2icig"))           // a subscript's: its index
        #expect(try !takesNothing("$s10AsyncPlain4BankCScAAAScA15unownedExecutorScevgTW"))  // a witness
        #expect(try !takesNothing("$s1Q11globalCountSivau"))         // an addressor
        #expect(try !takesNothing("$s1M1fyyF"))                      // a free function
        #expect(try !takesNothing("$s1Q3BoxC1vSivgTm"))              // a merged getter
    }

    /// A result type from the tree: a closure's own, also behind a
    /// specialization's prefix, which hid it from the printed name's closure
    /// test. The text then took the enclosing function's last arrow, saw it
    /// disagree with the closure's and declined. The names are from the
    /// toolchain's host dylibs.
    @Test func aResultTypeIsTheEntitysOwn() throws {
        let disassembler = Disassembler()
        func result(_ mangled: String) throws -> String? {
            Disassembler.swiftReturnTypeName(forDemangledName: try #require(disassembler.demangle(mangled)))
        }
        // `function signature specialization <Arg[1] = Dead> of closure #6
        // (…) -> Swift.Bool in static Optimizer.AliasAnalysis.register() -> ()`
        let specialized = "$s9Optimizer13AliasAnalysisV8registeryyFZSbSo14BridgedContextV_So0ebC0VSo0E5ValueVAJtcfU4_Tf4ndnn_n"
        #expect(try result(specialized) == "Swift.Bool")
        // `partial apply forwarder for generic not re-abstracted
        // specialization <Swift.String> of closure #1 (A.Element) ->
        // Swift.Bool in … lastIndex(of: A.Element) -> A.Index?`
        #expect(try result("$sSKsSQ7ElementRpzrlE9lastIndex2of0C0QzSgAB_tFSbABXEfU_SS_TG5TA") == "Swift.Bool")
        // A specialization that changes its result's ownership keeps its type.
        #expect(try result("$s19CompilerSwiftSyntax11SortedArray33_C10E6C1BC57BE70EF6A4BFC72F8F3AF7LLV12makeIterators08IndexingR0VySayxGGyFTf4n_g")
            .map { $0.hasPrefix("Swift.IndexingIterator<") } == true)
        // A subscript's getter returns its element; its setter and its
        // coroutines nothing; a property coroutine's resume funclet nothing.
        #expect(try result("$s4main4GridVyS2icig") == "Swift.Int")
        #expect(try result("$s4main4GridVyS2icis") == nil)
        #expect(try result("$s10AccessTwin5MeterC1nSivM") == nil)
        #expect(try result("$s10AccessTwin5MeterC1nSivM.resume.0") == nil)
        #expect(try result("$s4main1CC1fyS2iKF.cold.1") == nil)
        // A function that returns a closure returns two words.
        #expect(try result("$s10ClassParam11makeClosureySiycAA6HolderCF") == nil)
        // A local class's deallocator has no function type.
        #expect(try result("$s15EntitySignature9makeLocalyXlyF0D0L_CfD") == nil)
        #expect(try result("$s10AsyncPlain4BankCScAAAScA15unownedExecutorScevgTW") == "Swift.UnownedSerialExecutor")
    }

    /// A tail call forwards its callee's Int when the tree declares the
    /// callee an ordinary synchronous function returning one: a subscript
    /// getter, a specialization of an operator, an extension member. Their
    /// printed heads (`Meter.subscript.getter : (Swift.Int)`, `static
    /// Meter.<|> infix(…)`, `(extension in EntitySignature):Swift.Int.
    /// bumped(by:)`) failed the identifier test, and the branch rendered as
    /// a bare call with no `return` (entitysignature.swift, -O).
    @Test func aTailCallReturnsItsCalleesResultIfPresent() async throws {
        let path = "Fixtures/Sample/libEntitySignature.O.dylib"
        guard FileManager.default.fileExists(atPath: path) else { return }
        let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
        func view(_ prefix: String) throws -> String {
            try #require(functions.first { $0.displayName.hasPrefix(prefix) }, "\(prefix)").renderStructured()
        }
        let subscriptTail = try view("EntitySignature.tailSubscript(")
        #expect(subscriptTail.contains("return EntitySignature.Meter.subscript.getter("), Comment(rawValue: subscriptTail))
        let operatorTail = try view("EntitySignature.tailOperator(")
        #expect(operatorTail.contains("return function signature specialization <Arg[2] = Dead> of static EntitySignature.Meter.<|> infix("),
                Comment(rawValue: operatorTail))
        let extensionTail = try view("EntitySignature.tailExtension(")
        #expect(extensionTail.contains("return (extension in EntitySignature):Swift.Int.bumped(by:)("), Comment(rawValue: extensionTail))
        // A caller the text rejected: an extension member whose body is a
        // tail call.
        let viaTail = try view("(extension in EntitySignature):Swift.Int.viaTail(")
        #expect(viaTail.contains("return EntitySignature.tailExtension("), Comment(rawValue: viaTail))
    }

    /// Which callees and callers a tail call forwards a result through, by
    /// the tree: not a closure or a forwarder (which may return through x8
    /// whatever its printed type), not a merged function, nothing async or
    /// throwing, and no function-typed result.
    @Test func aTailForwardsOnlyAnOrdinaryFunctionsResult() throws {
        let disassembler = Disassembler()
        func forwards(_ mangled: String) throws -> Bool {
            Disassembler.tailForwardingSignature(try #require(disassembler.demangle(mangled))) != nil
        }
        #expect(try forwards("$s4main4GridVyS2icig"))                        // subscript getter
        #expect(try forwards("$s10AccessTwin5MeterCACycfC"))                 // allocator
        #expect(try !forwards("$s4main1CC1fyS2iKF"))                         // throws
        #expect(try !forwards("$s4main1CC1fyS2iKFTm"))                       // merged
        #expect(try !forwards("$s10ClassParam11makeClosureySiycAA6HolderCFSiycfU_"))    // closure
        #expect(try !forwards("$s10ClassParam11makeClosureySiycAA6HolderCFSiycfU_TA"))  // forwarder
        #expect(try !forwards("$s10ClassParam11makeClosureySiycAA6HolderCF"))  // returns a closure
        #expect(try !forwards("$s4main4GridVyS2icis"))                       // subscript setter
        // A specialization that rewrites its result, as
        // signatureSpecializationKeepsResult declines it in the text.
        #expect(try !forwards("$s19CompilerSwiftSyntax11SortedArray33_C10E6C1BC57BE70EF6A4BFC72F8F3AF7LLV12makeIterators08IndexingR0VySayxGGyFTf4n_g"))
    }

    /// A struct subscript's getter takes its indices first and a loadable
    /// self's words after them; its setter takes the new value and self's
    /// address in x20, and is never placed as a value self, even with a
    /// body that does not touch x20 (here, none).
    @Test func onlyASubscriptGetterTakesItsSelfAfterItsIndices() throws {
        let disassembler = Disassembler()
        let maps = ["main.Grid": FieldMap(typeName: "main.Grid", instanceSize: 8, fields: [(0, 8, "a", "Si")])]
        func placed(_ mangled: String) throws -> String? {
            let printed = try #require(disassembler.demangle(mangled))
            let function = DisassembledFunction(
                symbol: "_" + mangled, demangledName: printed, startAddress: 0x1000, instructions: [], source: .symbol)
            return Disassembler.swiftValueTypeSelfFields(
                of: function, fieldMaps: maps, enumCaseIndex: EnumCaseIndex(), classTypeIndex: ClassTypeIndex())?.typeName
        }
        #expect(try placed("$s4main4GridVyS2icig") == "main.Grid")   // getter
        #expect(try placed("$s4main4GridVyS2icis") == nil)           // setter
    }

    /// A printed name no `Disassembler.demangle` produced has no tree, and
    /// the text parse still decides it: a name the analysis builds itself,
    /// or one from another image. `ZZText` is a module no fixture has, so
    /// the process-wide bridge never holds these names.
    @Test func aNameWithNoTreeIsReadFromItsText() {
        #expect(SwiftEntitySignature.of(printed: "ZZText.Grid.subscript.getter : (Swift.Int) -> Swift.Int") == nil)
        // A struct subscript's getter places self after its indices.
        let maps = ["ZZText.Grid": FieldMap(typeName: "ZZText.Grid", instanceSize: 8, fields: [(0, 8, "a", "Si")])]
        func placed(_ printed: String) -> String? {
            let function = DisassembledFunction(
                symbol: "_$s6ZZText4GridVyS2icig", demangledName: printed, startAddress: 0x1000, instructions: [], source: .symbol)
            return Disassembler.swiftValueTypeSelfFields(
                of: function, fieldMaps: maps, enumCaseIndex: EnumCaseIndex(), classTypeIndex: ClassTypeIndex())?.typeName
        }
        #expect(placed("ZZText.Grid.subscript.getter : (Swift.Int) -> Swift.Int") == "ZZText.Grid")
        #expect(placed("ZZText.Grid.subscript.setter : (Swift.Int) -> Swift.Int") == nil)
        // A subscript getter's type is its signature: it returns its element.
        #expect(Disassembler.swiftReturnTypeName(forDemangledName: "ZZText.Grid.subscript.getter : (Swift.Int) -> Swift.Int")
            == "Swift.Int")
        // A constrained extension's static getter takes nothing: neither the
        // extension's module nor its clause is part of the identifier.
        #expect(Disassembler.getterTakesNoArguments(
            "static (extension in ZZText):ZZText.Task< where A == Swift.Never, B == Swift.Never>.isCancelled.getter : Swift.Bool",
            classTypeIndex: ClassTypeIndex()))
        #expect(Disassembler.getterTakesNoArguments(
            "static (extension in ZZText):ZZText.Task.isCancelled.getter : Swift.Bool", classTypeIndex: ClassTypeIndex()))
        #expect(Disassembler.getterTakesNoArguments(
            "static ZZText.Task< where A == Swift.Never>.isCancelled.getter : Swift.Bool", classTypeIndex: ClassTypeIndex()))
    }

    /// Every Swift symbol of every fixture: the tree's facts beside the
    /// printed-name parse's, by disagreement class. Set
    /// `SWIFTDC_SIGNATURE_AUDIT` to a file to write the list, and
    /// `SWIFTDC_SIGNATURE_AUDIT_PATHS` (colon-separated) to audit other
    /// binaries instead.
    @Test func treeAndTextAuditIfPresent() throws {
        let environment = ProcessInfo.processInfo.environment
        let paths: [String]
        if let listed = environment["SWIFTDC_SIGNATURE_AUDIT_PATHS"] {
            paths = listed.split(separator: ":").map(String.init)
        } else {
            let directory = "Fixtures/Sample"
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: directory),
                  names.contains("libSubscriptABI.dylib")
            else { return }
            paths = names.filter { $0.hasSuffix(".dylib") }.sorted().map { "\(directory)/\($0)" }
        }
        var seen = Set<String>()
        var read = 0
        var byClass: [String: [String]] = [:]
        for path in paths {
            guard let machO = try? BinaryLoader.load(path: path) else { continue }
            for symbol in machO.symbols where symbol.name.hasPrefix("_$s") {
                let mangled = String(symbol.name.dropFirst())
                guard seen.insert(mangled).inserted,
                      let node = try? demangleAsNode(mangled), node.kind == .global
                else { continue }
                let printed = node.print(using: .default)
                guard let tree = SwiftEntitySignature.read(global: node) else {
                    // A name the tree reads no entity from that the text
                    // parse splits anyway.
                    if DisassembledFunction.textSignature(printed) != nil {
                        let shape = node.children.map { "\($0.kind)" }.joined(separator: " ")
                        byClass["tree-none:\(shape)", default: []].append("\(mangled)\t\(printed)")
                    }
                    continue
                }
                read += 1
                for disagreement in tree.textDisagreements(printed: printed) {
                    byClass[disagreement, default: []].append("\(mangled)\t\(printed)")
                }
            }
        }
        #expect(read > 0)
        // On the fixtures the two agree but for a local class's members.
        // Its deinit and deallocator (`__deallocating_deinit in Local #1 in
        // M.f() -> Swift.AnyObject`) read their enclosing function's
        // signature from the text, and its initializers' result, the local
        // type `Local #1 in M.f() -> Swift.AnyObject`, is cut at its ` in `.
        // The tree reads no entity from names that are data, thunks
        // between conventions and default argument generators (`tree-none`).
        // A key path thunk helper's name carries the accessor it serves,
        // whose printed type the text splits as the helper's own
        // signature; the tree declares none (`tree-nil:other`), and no
        // other kind of name may land in that class.
        if environment["SWIFTDC_SIGNATURE_AUDIT_PATHS"] == nil {
            let disagreements = Set(byClass.keys.filter { !$0.hasPrefix("tree-none:") })
            let known: Set = ["tree-nil:deallocator", "tree-nil:destructor", "tree-nil:other", "result:allocator", "result:constructor"]
            #expect(disagreements.isSubset(of: known), "\(disagreements.sorted())")
            // So does code made for a type declared inside a function,
            // whose name carries that function's signature.
            let madeForAType = [
                "\ttype metadata accessor for ", " value witness for ", "\tlazy protocol witness table accessor for ",
                "\tbase witness table accessor for ", "\ttype metadata completion function for ",
            ]
            let notHelpers = (byClass["tree-nil:other"] ?? []).filter { line in
                !line.contains("\tkey path getter for ") && !line.contains("\tkey path setter for ")
                    && !madeForAType.contains { line.contains($0) }
            }
            #expect(notHelpers.isEmpty, "\(notHelpers.prefix(5))")
        }
        if let output = environment["SWIFTDC_SIGNATURE_AUDIT"] {
            var report = "symbols \(seen.count), signatures read \(read)\n"
            for (label, names) in byClass.sorted(by: { $0.key < $1.key }) {
                report += "\n== \(label): \(names.count)\n"
                for name in names.sorted() { report += name + "\n" }
            }
            try report.write(toFile: output, atomically: true, encoding: .utf8)
        }
    }
}

/// An operator's name is no nesting: `<`, `>`, `<=`, `>=` and `..<` after
/// their qualifier's dot opened or closed an angle, which hid the arrow, and
/// the function had no signature. A generic clause and a variadic parameter
/// beside one still nest and close.
@Test(arguments: [
    ("static Swift.Comparable.< infix(A, A) -> Swift.Bool", "static Swift.Comparable.< infix(A, A)", "Swift.Bool"),
    ("static Swift.Comparable.> infix(A, A) -> Swift.Bool", "static Swift.Comparable.> infix(A, A)", "Swift.Bool"),
    ("static Swift.Comparable.<= infix(A, A) -> Swift.Bool", "static Swift.Comparable.<= infix(A, A)", "Swift.Bool"),
    ("static Swift.Comparable.>= infix(A, A) -> Swift.Bool", "static Swift.Comparable.>= infix(A, A)", "Swift.Bool"),
    ("static Swift.Comparable...< infix(A, A) -> Swift.Range<A>", "static Swift.Comparable...< infix(A, A)", "Swift.Range<A>"),
    ("static M.Box.< infix<A>(M.Box<A>, M.Box<A>) -> Swift.Bool", "static M.Box.< infix<A>(M.Box<A>, M.Box<A>)", "Swift.Bool"),
    ("static M.Box.< infix(M.Box, (Swift.Int) -> Swift.Int) -> Swift.Bool", "static M.Box.< infix(M.Box, (Swift.Int) -> Swift.Int)", "Swift.Bool"),
    ("M.map(Swift.Array<(Swift.Int) -> Swift.Int>) -> Swift.Int", "M.map(Swift.Array<(Swift.Int) -> Swift.Int>)", "Swift.Int"),
    ("M.sum(Swift.Int...) -> Swift.Array<Swift.Int>", "M.sum(Swift.Int...)", "Swift.Array<Swift.Int>"),
])
func anOperatorNamesAngleIsNoNesting(name: String, head: String, result: String) {
    let text = DisassembledFunction.textSignature(name)
    #expect(text?.head == head)
    #expect(text?.result == result)
}
