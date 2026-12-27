import Ccapstone
import Testing
import Foundation
import Darwin
@testable import SwiftDecompilerCore

/// End-to-end assertions on the Swift-body pseudocode reconstruction, driven by
/// `Fixtures/Sample/libReconstruction.dylib` (build it with
/// `Fixtures/Sample/build.sh`). Each fixture function isolates one construct so
/// the recovered pseudocode can be asserted verbatim.
///
/// Absent the built fixture these skip, keeping `swift test` green on a clean
/// checkout — the same convention as the other `…IfPresent` tests.
private let reconstructionFixture = "Fixtures/Sample/libReconstruction.dylib"

/// The recovered pseudocode for every function matching `filter` in a fixture
/// variant, or nil when it hasn't been built.
private func reconstructionPseudo(
    _ filter: String, in fixture: String = reconstructionFixture
) async throws -> String? {
    guard FileManager.default.fileExists(atPath: fixture) else { return nil }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default)
            .disassemble(path: fixture, functionFilter: filter)
    }
    return functions.map { $0.renderPseudo() }.joined(separator: "\n")
}

/// The recovered *structured* view (if/else/while) for every function matching
/// `filter`, or nil when the fixture hasn't been built.
private func reconstructionStructured(
    _ filter: String, in fixture: String = reconstructionFixture
) async throws -> String? {
    guard FileManager.default.fileExists(atPath: fixture) else { return nil }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default)
            .disassemble(path: fixture, functionFilter: filter)
    }
    return functions.map { $0.renderStructured() }.joined(separator: "\n")
}

// MARK: - Comparisons (NZCV + cset)

@Test func recoversComparisonReturnsIfPresent() async throws {
    // `x > 0` lowers to `0 - x < 0` (constant on the left); operand
    // normalization mirrors it back to the source form `arg0 > 0`.
    guard let positive = try await reconstructionPseudo("isPositive") else { return }
    #expect(positive.contains("return (arg0 > 0)"))

    guard let equal = try await reconstructionPseudo("isEqual") else { return }
    #expect(equal.contains("return (arg0 == arg1)"))

    guard let atLeast = try await reconstructionPseudo("atLeast") else { return }
    #expect(atLeast.contains("return (arg0 >= arg1)"))
}

// MARK: - U1: signed/unsigned comparison distinction (type lattice)

/// A signed range check `x >= 0 && x < N` optimizes to a single UNSIGNED
/// comparison; the type lattice recovers the range idiom rather than a bare
/// signed `(x < N)` (which would be true for negative x, unlike the machine —
/// proven equivalent to the unsigned machine compare by differential test). At
/// `-Onone` the two source comparisons appear directly; at `-O` the unsigned
/// lowering recovers `(0 <= x) && (x < N)`.
@Test func recoversSignedRangeCheckIfPresent() async throws {
    guard let onone = try await reconstructionPseudo("rangeCheck") else { return }
    #expect(onone.contains("(arg0 >= 0)") && onone.contains("(arg0 < 100)"))

    guard let opt = try await reconstructionPseudo(
        "rangeCheck", in: "Fixtures/Sample/libReconstruction.opt.dylib") else { return }
    #expect(opt.contains("return ((0 <= arg0) && (arg0 < 100))"))
    #expect(!opt.contains("return (arg0 < 100)")) // the U1 defect must not reappear

    // A COMPUTED signed value (x + 1) must still recover the range idiom — the
    // constant is signedness-neutral, so structural inference keeps it signed.
    guard let computed = try await reconstructionPseudo(
        "computedRange", in: "Fixtures/Sample/libReconstruction.opt.dylib") else { return }
    #expect(computed.contains("return ((0 <= (arg0 + 1)) && ((arg0 + 1) < 100))"))
    #expect(!computed.contains("<\u{1D41}")) // not exposed-unsigned — the type is known
}

/// Adversarial: a genuine signed comparison stays signed — the fix is scoped to
/// unsigned condition codes and must not disturb ordinary signed `<`.
@Test func keepsSignedComparisonSignedIfPresent() async throws {
    for fixture in [reconstructionFixture, "Fixtures/Sample/libReconstruction.opt.dylib"] {
        guard let s = try await reconstructionPseudo("signedLess", in: fixture) else { continue }
        #expect(s.contains("return (arg0 < 100)"))
    }
}

// MARK: - Argument seeding (integer + floating-point)

@Test func recoversScalarArgumentsIfPresent() async throws {
    guard let addThree = try await reconstructionPseudo("addThree") else { return }
    #expect(addThree.contains("return ((arg0 + arg1) + arg2)"))

    guard let hypot = try await reconstructionPseudo("hypotenuse") else { return }
    #expect(hypot.contains("return sqrt(((arg0 * arg0) + (arg1 * arg1)))"))

    // Mixed: an integer parameter in x0, a floating-point one in v0. The
    // `scvtf` is part of the value (`Double(n) * f`); dropped, it read
    // `(arg0 * arg1)`, an Int times a Double.
    guard let scaled = try await reconstructionPseudo("scaleInt") else { return }
    #expect(scaled.contains("return (Double(arg0) * arg1)"))

    // A floating-point constant in an expression renders as its decimal, not
    // the raw IEEE-754 bit pattern, because the expression reaches a Double arg.
    guard let poly = try await reconstructionPseudo("polynomial") else { return }
    #expect(poly.contains("return ((arg0 * arg0) + 3.14)"))
    #expect(!poly.contains("0x"))

    // An fmov-encodable constant is decoded from its machine encoding, not a
    // literal-pool load, and renders as its decimal.
    guard let scaled = try await reconstructionPseudo("scaled") else { return }
    #expect(scaled.contains("return (arg0 * 2.5)"))
}

// MARK: - HFA struct decomposition

@Test func decomposesHFAStructSelfAndArgumentsIfPresent() async throws {
    // A computed-property getter: self decomposed into self.x / self.y.
    guard let magnitude = try await reconstructionPseudo("magnitudeSquared") else { return }
    #expect(magnitude.contains("return ((self.x * self.x) + (self.y * self.y))"))

    // A method taking a by-value struct parameter: arg0.x / arg0.y recovered.
    guard let dot = try await reconstructionPseudo("Vec2.dot") else { return }
    // `self` follows the formal arguments: d0/d1 = other, d2/d3 = self. The
    // old pin had them swapped (ABISourceLoweringTests runs the same shape).
    #expect(dot.contains("return ((self.x * arg0.x) + (self.y * arg0.y))"), "\(dot)")
}

// MARK: - Class vtable property access

@Test func namesVTablePropertyAccessIfPresent() async throws {
    guard let doubled = try await reconstructionPseudo("doubled") else { return }
    #expect(expandingResultBindingsForAssertions(doubled).contains("return (self.value + self.value)"))

    guard let advance = try await reconstructionPseudo("advance") else { return }
    #expect(expandingResultBindingsForAssertions(advance).contains("self.value = (self.value + self.step)"))

    guard let reset = try await reconstructionPseudo("reset") else { return }
    #expect(reset.contains("self.value = 0"))
}

// MARK: - Dynamic casts

@Test func recoversDynamicCastsIfPresent() async throws {
    guard let optional = try await reconstructionPseudo("castOptional") else { return }
    #expect(optional.contains("as? Reconstruction.Dog"))

    guard let forced = try await reconstructionPseudo("castForced") else { return }
    #expect(forced.contains("as! Reconstruction.Dog"))

    guard let string = try await reconstructionPseudo("castToString") else { return }
    #expect(string.contains("as? Swift.String"))
}

// MARK: - Single-register (reference) Optional nil checks (O1, type lattice)

/// A reference (class) optional is one register with `nil == 0`, so its nil
/// check reconstructs as `!= nil` / `== nil`. A value (struct) optional is
/// multi-register (payload + tag) and must decline — never mis-seeded.
@Test func reconstructsReferenceOptionalNilCheckIfPresent() async throws {
    for fixture in [reconstructionFixture, "Fixtures/Sample/libReconstruction.opt.dylib"] {
        guard let has = try await reconstructionPseudo("hasAnimal", in: fixture) else { continue }
        #expect(has.contains("return (arg0 != nil)"))

        guard let isNil = try await reconstructionPseudo("isNilAnimal", in: fixture) else { continue }
        #expect(isNil.contains("return (arg0 == nil)"))
    }

    // Adversarial: a struct optional is multi-register — it must NOT be seeded as
    // a single-register nil check (no `!= nil`, no `!= 0`).
    guard let vec = try await reconstructionPseudo("hasVec") else { return }
    #expect(!vec.contains("!= nil") && !vec.contains("arg0 != 0"))
}

// MARK: - Ternary / select reconstruction (control-flow value merge)

@Test func reconstructsTernarySelectIfPresent() async throws {
    // `-Onone` diamond: two arms store into a merge slot. Semantically
    // equivalent — the compiler tests `x >= 0`, not `x < 0`.
    guard let clamp = try await reconstructionPseudo("clampLow") else { return }
    #expect(clamp.contains("return ((arg0 >= 0) ? arg0 : 0)"))

    guard let maxOf = try await reconstructionPseudo("maxOf") else { return }
    #expect(maxOf.contains(" ? ") && maxOf.contains("arg0") && maxOf.contains("arg1"))

    // The `Bool` parameter `c` arrives as a bit-0 test `(c & 1) == 0`; Bool-arg
    // recognition folds it to `!c`, so the ternary reads like the source
    // `c ? a + 1 : a - 1` (the compiler tested the false arm first).
    guard let pick = try await reconstructionPseudo("pickInc") else { return }
    #expect(pick.contains("return (!arg0 ? (arg1 - 1) : (arg1 + 1))"))
}

/// The optimized build lowers the ternary to a branchless `csel`; it must
/// reconstruct the same select — and survive stripping, since the value tracer
/// needs no symbols for it.
@Test func reconstructsOptimizedTernaryIfPresent() async throws {
    for fixture in ["Fixtures/Sample/libReconstruction.opt.dylib",
                    "Fixtures/Sample/libReconstruction.opt.stripped.dylib"] {
        guard let maxOf = try await reconstructionPseudo("maxOf", in: fixture) else { continue }
        #expect(maxOf.contains("return ((arg1 > arg0) ? arg1 : arg0)"))
    }
}

/// Adversarial: a three-way merge is not a clean 2-arm diamond, so the tool must
/// decline to reconstruct a select rather than fabricate one.
@Test func declinesToGuessNonDiamondSelectIfPresent() async throws {
    guard let threeWay = try await reconstructionPseudo("threeWay") else { return }
    #expect(!threeWay.contains(" ? ")) // no fabricated select
}

/// Pointer-optional nil-coalescing: one register (nil == 0), so at -O it
/// reconstructs as a select — semantically `arg0 ?? arg1`.
@Test func reconstructsPointerNilCoalescingIfPresent() async throws {
    guard let ptr = try await reconstructionPseudo(
        "ptrOrElse", in: "Fixtures/Sample/libReconstruction.opt.dylib") else { return }
    #expect(ptr.contains("return ((arg0 == 0) ? arg1 : arg0)"))
}

/// Adversarial: a TAGGED optional (`Int?`, payload + tag byte in separate
/// registers) has no single-register nil check, so nil-coalescing over it must
/// decline rather than guess — in both debug and optimized builds.
@Test func declinesTaggedOptionalNilCoalescingIfPresent() async throws {
    for fixture in [reconstructionFixture, "Fixtures/Sample/libReconstruction.opt.dylib"] {
        guard let opt = try await reconstructionPseudo("intOrDefault", in: fixture) else { continue }
        #expect(!opt.contains(" ? ")) // no fabricated select over the tag
    }
}

/// Adversarial: a tagged optional RETURN keeps its nil outside x0 (a tag in w1
/// for `Int?`, an extra inhabitant for an enum's optional). Read as the whole
/// result, x0 printed nil as `0` and `Tier?`'s nil as its raw tag.
@Test func declinesTaggedOptionalReturnIfPresent() async throws {
    for fixture in ["Fixtures/Sample/libIndirect.dylib", "Fixtures/Sample/libIndirect.opt.dylib"] {
        for name in ["nextUnlessZero", "rankUnlessZero"] {
            guard let text = try await reconstructionPseudo(name, in: fixture) else { continue }
            #expect(text.contains(name))
            #expect(!text.contains("return ("), Comment(rawValue: "\(fixture)\n\(text)"))
        }
    }
}

// MARK: - Robustness edge cases

@Test func handlesArithmeticEdgeCasesIfPresent() async throws {
    // A constant return.
    guard let constant = try await reconstructionPseudo("constant") else { return }
    #expect(constant.contains("return 42"))

    // A deeply nested expression (exercises the bounded expression tree).
    guard let deep = try await reconstructionPseudo("deepNest") else { return }
    #expect(deep.contains("return (((arg0 + arg1) * (arg2 - arg3)) + ((arg0 - arg2) * (arg1 + arg3)))"))

    // All eight integer argument registers.
    guard let eight = try await reconstructionPseudo("eightArgs") else { return }
    #expect(eight.contains("arg7"))

    // Interleaved integer (x0/x1) and floating-point (v0/v1) parameters —
    // the two Doubles are arg1 and arg3.
    guard let mixed = try await reconstructionPseudo("interleaved") else { return }
    #expect(mixed.contains("return (arg1 + arg3)"))
}

// MARK: - Homogeneous array literals

@Test func recoversArrayLiteralsIfPresent() async throws {
    guard let triple = try await reconstructionPseudo("triple") else { return }
    #expect(triple.contains("return [10, 20, 30]"))

    guard let pair = try await reconstructionPseudo("pairOf") else { return }
    #expect(pair.contains("return [arg0, arg1]"))

    // A non-Int element type (Double stride) recovers too.
    guard let doubles = try await reconstructionPseudo("doublesOf") else { return }
    #expect(doubles.contains("return [arg0, arg1]"))
}

// MARK: - Wider arithmetic and layout edge cases

@Test func recoversWiderArithmeticIfPresent() async throws {
    guard let bits = try await reconstructionPseudo("bitOps") else { return }
    #expect(bits.contains("return ((arg0 & arg1) | (arg0 << 2))"))

    // Float parameters seed v-registers just as Double does.
    guard let float = try await reconstructionPseudo("floatMath") else { return }
    #expect(float.contains("return ((arg0 * arg1) + arg0)"))

    // Integer division (sdiv), distinct from the FP divide path.
    guard let div = try await reconstructionPseudo("intDivide") else { return }
    #expect(div.contains("return (arg0 / arg1)"))

    // Remainder — folded from the sdiv/mul/sub the compiler emits.
    guard let rem = try await reconstructionPseudo("remainder") else { return }
    #expect(rem.contains("return (arg0 % arg1)"))

    // Fused multiply-add (madd): `a + b * c`.
    guard let fma = try await reconstructionPseudo("fusedMultiplyAdd") else { return }
    #expect(fma.contains("return (arg0 + (arg1 * arg2))"))

    // A 3-field HFA struct decomposes self across d0, d1, d2.
    guard let luminance = try await reconstructionPseudo("luminance") else { return }
    #expect(luminance.contains("return ((self.r + self.g) + self.b)"))
}

// MARK: - No-payload enum case naming

/// A no-payload enum's returned tag is its declaration index, so it names the
/// case (`.south` is tag 2). The case names live in `__swift5_fieldmd`, which
/// `strip` does not touch.
///
/// Asserted at `-Onone` only. At `-O` the fixture's two case-returning functions,
/// `heading` (`.south`) and `urgency` (`.high`), both lower to `mov w0, #2; ret`
/// and the linker folds them onto one address; two distinct symbols name it, so
/// the identical-code-folding guard correctly declines it (there is no single
/// function there — see `IdenticalCodeFoldingTests`). That is a property of the
/// binary, not of the reconstruction.
@Test func namesNoPayloadEnumCasesIfPresent() async throws {
    guard let heading = try await reconstructionPseudo("heading", in: reconstructionFixture) else { return }
    #expect(heading.contains("return Reconstruction.Direction.south"))

    // A raw-value enum names by DECLARATION INDEX, not the raw value: `.high` is
    // tag 2 even though its `rawValue` is 12. Same `-Onone`-only reason as above:
    // at `-O`, `urgency` is one of the symbols folded onto the shared tag-2 body.
    guard let urgency = try await reconstructionPseudo("urgency") else { return }
    #expect(urgency.contains("return Reconstruction.Priority.high"))
}

/// A PAYLOAD enum's empty case is named when — and only when — its encoding is
/// statically PROVABLE. `Token.eof` is a tagged multi-payload empty case whose
/// exact bytes `SwiftInspection.EnumLayoutCalculator` resolves offline (payload
/// bytes 0, tag byte 2); swiftdc matches the returned registers (x0 = payload 0,
/// x1 = tag 2) against that pattern and names it. This is not the fabrication a
/// bare-tag heuristic would have been — a returned immediate does NOT index a
/// payload enum's cases — it is an exact byte match, a proof. It therefore holds
/// across `-Onone`, `-O`, and stripped (the field-reflection metadata the layout
/// reads survives `strip`).
///
/// The decline half — refusing to name a case whose bytes are NOT statically
/// resolvable (extra-inhabitant-encoded), an oversized (indirectly-returned)
/// enum, or a non-matching value — is pinned adversarially in
/// `PayloadEnumCaseIndexTests`, where the unprovable shapes the fixtures do not
/// contain can be exercised directly.
@Test func namesProvablePayloadEnumCaseIfPresent() async throws {
    for fixture in [reconstructionFixture,
                    "Fixtures/Sample/libReconstruction.opt.dylib",
                    "Fixtures/Sample/libReconstruction.opt.stripped.dylib"] {
        guard let end = try await reconstructionPseudo("endToken", in: fixture) else { continue }
        #expect(end.contains("Reconstruction.Token.eof"))   // proven, not guessed
        #expect(!end.contains("return 0"))                   // no longer the raw fallback
    }
}

// MARK: - Enum equality against a case literal

/// A no-payload enum parameter compared to a case literal reconstructs the
/// comparison and names the case — identically across debug, optimized, and
/// stripped, since both the `__derived_enum_equals` (-Onone) and masked-tag
/// compare (-O) lowerings resolve the tag through `__swift5_fieldmd`.
@Test func reconstructsEnumEqualityIfPresent() async throws {
    for fixture in [reconstructionFixture,
                    "Fixtures/Sample/libReconstruction.opt.dylib",
                    "Fixtures/Sample/libReconstruction.opt.stripped.dylib"] {
        guard let north = try await reconstructionPseudo("isNorth", in: fixture) else { continue }
        #expect(north.contains("return (arg0 == Reconstruction.Direction.north)"))

        // `!=` recovered from the compiler's `^ 1` logical negation.
        guard let west = try await reconstructionPseudo("notWest", in: fixture) else { continue }
        #expect(west.contains("return (arg0 != Reconstruction.Direction.west)"))

        // Two enum values (no case literal): the synthesized `==` folds to a
        // plain equality with nothing to name.
        guard let same = try await reconstructionPseudo("sameHeading", in: fixture) else { continue }
        #expect(same.contains("return (arg0 == arg1)"))
    }
}

/// Adversarial: a PAYLOAD enum's `==` names no case from the call to the
/// synthesized `==` (-Onone), so the reconstruction must not fabricate
/// `.ping` there. At -O the test is inlined to the tag byte, `(w1 & 0xff)
/// == 1`, and `ping` is the only case with tag 1: that names it.
@Test func declinesPayloadEnumEqualityNamingIfPresent() async throws {
    if let ping = try await reconstructionPseudo("isPing", in: reconstructionFixture) {
        #expect(!ping.contains(".ping"), Comment(rawValue: ping))
    }
    if let ping = try await reconstructionPseudo("isPing", in: "Fixtures/Sample/libReconstruction.opt.dylib") {
        #expect(ping.contains("return (arg0 == Reconstruction.Msg.ping)"), Comment(rawValue: ping))
    }
}

/// An `if` over a no-payload enum: the compiler lowers the guard as a falsity
/// test (`(d == .case) == 0 ? … : …`), which the reconstruction peels so the
/// ternary reads cleanly. Build-agnostic — debug keeps the `!=` arm, `-O` the
/// `==` arm — but neither leaves a `== 0` / `!= 0` boolean double-negation.
@Test func peelsEnumFalsityTestIfPresent() async throws {
    for fixture in [reconstructionFixture,
                    "Fixtures/Sample/libReconstruction.opt.dylib",
                    "Fixtures/Sample/libReconstruction.opt.stripped.dylib"] {
        guard let north = try await reconstructionPseudo("northScore", in: fixture) else { continue }
        #expect(north.contains("Reconstruction.Direction.north"))
        #expect(north.contains(" ? "))               // a ternary was recovered
        #expect(!north.contains("== 0)"))             // no leftover falsity test
        #expect(!north.contains("!= 0)"))
    }
}

// MARK: - Switch over a tag (N-way value merge → nested ternary)

/// A switch over a no-payload enum reconstructs as a nested ternary with every
/// case named and the fall-through as the final else. Asserted at `-Onone`,
/// where the cascade is intact; at `-O` the optimizer collapses this particular
/// switch to arithmetic (`(tag & 0xff) + 1`), which the arithmetic path already
/// recovers — a different but equally faithful form.
@Test func reconstructsEnumSwitchIfPresent() async throws {
    guard let rank = try await reconstructionPseudo("rank") else { return }
    #expect(rank.contains("return ((arg0 == Reconstruction.Direction.north) ? 1 "
        + ": ((arg0 == Reconstruction.Direction.east) ? 2 "
        + ": ((arg0 == Reconstruction.Direction.south) ? 3 : 4)))"))
}

/// A switch over an `Int` uses the `n != k` fall-through lowering rather than
/// the enum's `tag == k` taken edge; the resolver's reaching-condition
/// unification recovers the same nested ternary. Operand normalization mirrors
/// the `subs`-derived constant back to the right (`arg0 == 1`, not `1 == arg0`),
/// so every arm reads consistently.
@Test func reconstructsIntegerSwitchIfPresent() async throws {
    guard let grade = try await reconstructionPseudo("gradeOf") else { return }
    #expect(grade.contains("((arg0 == 0) ? 10 : ((arg0 == 1) ? 20 : ((arg0 == 2) ? 30 : 99)))"))
}

/// Negative integer constants render as signed decimals (`-1`), not the
/// 16-digit two's-complement hex the immediate is stored as; a genuine large
/// unsigned mask stays hex, so the narrow negative window never mislabels one.
@Test func rendersNegativeConstantsIfPresent() async throws {
    guard let polarity = try await reconstructionPseudo("polarity") else { return }
    #expect(polarity.contains("((arg0 == 0) ? -1 : ((arg0 == 1) ? -2 : -3))"))

    guard let mask = try await reconstructionPseudo("highMask") else { return }
    #expect(mask.contains("0xff00000000000000")) // not relabelled negative
    #expect(!mask.contains("return -"))
}

/// A constant returned from a Bool- or floating-point-typed function reads per
/// its declared type: `true`/`false`, and a float decimal rather than the raw
/// IEEE-754 bit pattern the immediate stores.
@Test func rendersTypedReturnConstantsIfPresent() async throws {
    guard let flag = try await reconstructionPseudo("alwaysTrue") else { return }
    #expect(flag.contains("return true"))

    guard let pi = try await reconstructionPseudo("piValue") else { return }
    #expect(pi.contains("return 3.14159"))
    #expect(!pi.contains("0x")) // not the raw bit pattern
}

/// A `Bool` parameter is recognized as a boolean, so `!b` folds to `!arg0`
/// instead of the lowered `(arg0 ^ 1) & 1`.
@Test func foldsBoolArgumentNegationIfPresent() async throws {
    guard let neg = try await reconstructionPseudo("negateFlag") else { return }
    #expect(neg.contains("return !arg0"))
    #expect(!neg.contains("^ 1")) // no leftover masked xor
}

/// Unary negation is emitted as `0 - x` and folds back to `-x`; a genuine
/// subtraction from a constant keeps its `-`.
@Test func foldsUnaryNegationIfPresent() async throws {
    guard let abs = try await reconstructionPseudo("absValue") else { return }
    #expect(abs.contains("return ((arg0 >= 0) ? arg0 : -arg0)"))
    #expect(!abs.contains("(0 - arg0)")) // not the raw subtract-from-zero

    guard let sub = try await reconstructionPseudo("fromHundred") else { return }
    #expect(sub.contains("return (100 - arg0)")) // genuine subtraction untouched
}

/// Short-circuit `&&`/`||` lower to a select with a `false`/`true` literal arm;
/// they reconstruct as the logical operator, with a compound condition nesting.
/// The adversarial ternaries (`clampLow`/`maxOf`/`pickInc`, asserted elsewhere)
/// carry a `0`/`1` but a non-boolean other arm, so they stay plain ternaries.
@Test func reconstructsLogicalOperatorsIfPresent() async throws {
    guard let and = try await reconstructionPseudo("bothTrue") else { return }
    #expect(and.contains("return (arg0 && arg1)"))

    guard let or = try await reconstructionPseudo("eitherTrue") else { return }
    #expect(or.contains("return (arg0 || arg1)"))

    guard let range = try await reconstructionPseudo("withinRange") else { return }
    #expect(range.contains("return ((arg0 >= 0) && (arg0 < 10))"))

    // `x > 1` lowers constant-left (`1 < x`); normalization applies inside the
    // `&&` operand too, so it reads `(arg0 > 1)` not `(1 < arg0)`.
    guard let above = try await reconstructionPseudo("aboveOneBelowTen") else { return }
    #expect(above.contains("return ((arg0 > 1) && (arg0 < 10))"))
}

// MARK: - Checked-arithmetic overflow-trap folding (structured view)

@Test func foldsOverflowTrapsInStructuredViewIfPresent() async throws {
    // A checked `+=` loop: the `while` structure survives, but the two per-`+`
    // overflow guards (`adds; cset vs; tbnz trap`) are folded away — no trap noise.
    if let accumulate = try await reconstructionStructured("accumulate") {
        #expect(accumulate.contains("while"))
        #expect(!accumulate.contains("trap()"))
        // Balanced braces — folding never produces structurally broken output.
        #expect(accumulate.filter { $0 == "{" }.count == accumulate.filter { $0 == "}" }.count)
    }
    // Straight-line checked add: overflow guard folds, leaving no trap in the body.
    if let checked = try await reconstructionStructured("checkedSum") {
        #expect(!checked.contains("trap()"))
    }
}

// MARK: - Loop induction variables (structured view)

@Test func namesLoopInductionVariableIfPresent() async throws {
    // A linear counter (init constant, step +1) is a genuine induction variable:
    // it is named `i`, and the header exit-test rotates into the loop condition,
    // so the loop reads `while (i < arg0)` instead of `while (true) { if (x9 >=
    // x10) … }`.
    if let countTo = try await reconstructionStructured("countTo") {
        #expect(countTo.contains("while (i < arg0)"))
    }
    // Adversarial: a NON-linear update (`i *= 2`) is not an `i ± c` recurrence, so
    // the induction pass declines — the comparison stays in raw registers, and no
    // induction variable or `i += …` body update is fabricated.
    if let doubleUntil = try await reconstructionStructured("doubleUntil") {
        #expect(!doubleUntil.contains("(i "))
        #expect(!doubleUntil.contains("i +="))
    }
}

@Test func rotatesLoopHeaderTestIntoWhileConditionIfPresent() async throws {
    // A header that is purely the loop test rotates into `while (cond) { … }`
    // (here with the named induction variable), and the proven induction step
    // renders as the body update `i += 1` — filling what was an empty body.
    if let countTo = try await reconstructionStructured("countTo") {
        #expect(countTo.contains("while (i < arg0)"))
        #expect(countTo.contains("i += 1"))
        #expect(!countTo.contains("while (true)"))
    }
    // Adversarial: a `for x in array` header does real work each iteration
    // (`iterator.next()`), so its test cannot be hoisted — it stays `while (true)`.
    if let sumArray = try await reconstructionStructured("sumArray") {
        #expect(sumArray.contains("while (true)"))
    }
}

@Test func recoversLoopAccumulatorIfPresent() async throws {
    // A loop-carried accumulator (`total += i`, a coupled recurrence) reconstructs
    // as a body update alongside the counter's advance — accumulate then advance:
    //   while (i < n) { sum += i; i += 1 }
    if let accumulate = try await reconstructionStructured("accumulate") {
        #expect(accumulate.contains("sum += i"))
        #expect(accumulate.contains("i += 1"))
        // Order: accumulate before advance.
        if let sum = accumulate.range(of: "sum += i"), let inc = accumulate.range(of: "i += 1") {
            #expect(sum.lowerBound < inc.lowerBound)
        }
    }
    // Adversarial: a non-linear loop (`i *= 2`) has no proven recurrence, so no
    // accumulator or increment is fabricated.
    if let doubleUntil = try await reconstructionStructured("doubleUntil") {
        #expect(!doubleUntil.contains("sum "))
        #expect(!doubleUntil.contains("+= "))
    }
}

@Test func namesSwiftErrorCheckIfPresent() async throws {
    // A throwing call's error check tests the Swift error register x21 against
    // zero; it reconstructs as `error != nil` rather than a raw register.
    if let tryOrDefault = try await reconstructionStructured("tryOrDefault") {
        #expect(tryOrDefault.contains("error != nil") || tryOrDefault.contains("error == nil"))
        #expect(!tryOrDefault.contains("(x21 "))
    }
    // Adversarial: a plain non-throwing function does not thread swifterror, so
    // the gate does not fire and no `error` name is fabricated.
    if let isPositive = try await reconstructionStructured("isPositive") {
        #expect(!isPositive.contains("error"))
    }
}

/// Soundness regression (tracer / `--pseudo`). A do/catch that returns a value
/// used to fabricate an always-false `(0 != 0)` select condition: the tracer
/// back-substituted the Swift error register (x21), cleared to 0 by `mov x21,#0`
/// before the throwing call, as a live value in the post-call error check. A
/// wrong render — the project's top severity. A throwing call now invalidates
/// x21 (it is the swifterror out-register the callee redefines), so the tracer
/// declines the unrecoverable condition instead of inventing a constant one.
///
/// The sibling test above guards the `--structured` view (named by the
/// structurer); this guards the `--pseudo` view (built by the tracer), where the
/// fabrication actually lived and no test reached it.
@Test func declinesDoCatchSelectRatherThanFabricatingIfPresent() async throws {
    guard let pseudo = try await reconstructionPseudo("tryOrDefault") else { return }
    // A condition comparing two constants is always invented — a real error
    // check tests a value. These are the exact forms a stale, cleared x21
    // produced: `(0 != 0)` from cbnz, `(0 == 0)` from cbz. The wrapping paren
    // is load-bearing — matching bare `0 == 0` would also hit a legitimate
    // `arg0 == 0` (the `0` ending `arg0` plus ` == 0`).
    #expect(!pseudo.contains("(0 != 0)"), "fabricated always-false condition: \(pseudo)")
    #expect(!pseudo.contains("(0 == 0)"), "fabricated always-true condition: \(pseudo)")
    // The throwing call itself is still recovered, not dropped.
    #expect(pseudo.contains("mightFail"))
}

@Test func decomposesSmallIntegerStructSelfIfPresent() async throws {
    // A small (<= 16 byte) integer struct passes `self` decomposed in x0/x1, so a
    // getter names the fields (`self.a + self.b`) instead of a blank body.
    if let sum = try await reconstructionPseudo("IntPair.sum") {
        #expect(sum.contains("return (self.a + self.b)"))
    }
    // A sub-word field still takes a register of its own: `flag` (Bool) in
    // w0, `count` in x1 (`mov x0, x1; ret`). Under the old offset/8 mapping
    // this declined; each field now takes the next register of its bank.
    if let mixed = try await reconstructionPseudo("MixedPair.justCount") {
        #expect(mixed.contains("return self.count"), "\(mixed)")
    }
    // A method with parameters passes `self` AFTER them in the shared GPR
    // bank: `combine(_ k:)` has k in x0 and self in x1/x2. The non-commutative
    // `a * k + b` proves the order: read the other way it is `k * a + …`.
    if let combine = try await reconstructionPseudo("IntPair.combine") {
        #expect(combine.contains("return ((self.a * arg0) + self.b)"), "\(combine)")
    }
}

@Test func decomposesThreeAndFourWordIntegerStructSelfIfPresent() async throws {
    // The Swift convention explodes an all-integer struct across the first FOUR
    // general registers x0…x3 (field at offset 8·n in x{n}), not just x0/x1. A
    // getter reads its field straight from that register — third at x2, d at x3.
    if let readThird = try await reconstructionPseudo("IntTriple.readThird") {
        #expect(readThird.contains("return self.third"))
    }
    if let total = try await reconstructionPseudo("IntTriple.total") {
        #expect(total.contains("self.first"))
        #expect(total.contains("self.second"))
        #expect(total.contains("self.third"))
    }
    if let readD = try await reconstructionPseudo("IntQuad.readD") {
        #expect(readD.contains("return self.d"))    // 4th field, offset 0x18 -> x3
    }
    // Mixing an `Int` (GPR) and a `Double` (SIMD): each field takes the next
    // register of its own bank, n in x0 and d in d0 (`str x0, [sp]; str d0,
    // [sp, #8]`), never the `x{n} = offset/8` mapping that would pull the
    // Double from the GPR bank.
    if let readN = try await reconstructionPseudo("IntThenDouble.readN") {
        #expect(readN.contains("return self.n"), "\(readN)")
    }
}

@Test func rendersModifyCoroutineYieldIfPresent() async throws {
    // A resilient module's synthesized `_modify` accessor is a yield_once
    // coroutine whose ramp yields the mutable storage address in x1 (the result
    // is `{ continuation, yields… }`, continuation in x0). For a stored property
    // that is `&self.field`, so `count.modify` renders `yield &self.count`.
    let resilient = "Fixtures/Sample/libReconstruction.resilient.dylib"
    if let count = try await reconstructionPseudo("Accessors.count.modify", in: resilient) {
        #expect(count.contains("yield &self.count"))
    }
    if let enabled = try await reconstructionPseudo("Accessors.enabled.modify", in: resilient) {
        #expect(enabled.contains("yield &self.enabled"))    // offset > 0 (add x1, x20, #n)
    }
    // Adversarial: an explicit `_modify` that yields a differently-named backing
    // field (`exposed.modify` yields `&self._backing`). The property name and the
    // yielded field disagree, so naming the storage would be a guess — decline.
    // The ramp still yields there, and says so without naming what
    // (`yield ?`, coroutineramp.swift).
    if let exposed = try await reconstructionPseudo("BackedWrapper.exposed.modify", in: resilient) {
        #expect(exposed.contains("no statement recovered"))
        #expect(!exposed.contains("yield &") && exposed.contains("yield ?"), "\(exposed)")
    }
}

@Test func resolvesSameSimpleNameTypesToTheirOwnFieldsIfPresent() async throws {
    // Field maps are keyed by SIMPLE name, so two distinct nested `Pair` types
    // (HolderA's 2-field, HolderB's 3-field) collide on one key. Qualified-name
    // keys let a resolved qualified self-type reach its OWN map: each getter names
    // its own fields, and NEVER the other type's — the collision neither fabricates
    // (the earlier bug) nor over-declines (the interim stopgap).
    if let sum = try await reconstructionPseudo("HolderA.Pair.sum") {
        #expect(sum.contains("return (self.alpha + self.beta)"))   // recovered, its own fields
        #expect(!sum.contains("self.gamma"))                       // never HolderB's
        #expect(!sum.contains("self.delta"))
        #expect(!sum.contains("self.epsilon"))
    }
    if let total = try await reconstructionPseudo("HolderB.Pair.total") {
        #expect(total.contains("self.gamma"))                      // recovered, its own fields
        #expect(total.contains("self.epsilon"))
        #expect(!total.contains("self.alpha"))                     // never HolderA's
        #expect(!total.contains("self.beta"))
    }
    // Control: a uniquely-named struct still resolves its own fields.
    if let intPair = try await reconstructionPseudo("IntPair.sum") {
        #expect(intPair.contains("return (self.a + self.b)"))
    }
    // The same, on the INDIRECT-self path: two nested `Wide` types share a simple
    // name and are >16 bytes, so `self` arrives as a pointer and the type is
    // resolved from the demangled name rather than register decomposition. The
    // qualified key must still reach each type's OWN layout.
    if let firstW = try await reconstructionPseudo("OuterX.Wide.firstW") {
        #expect(firstW.contains("return self.w1"))
        #expect(!firstW.contains("self.v1"))       // never OuterY's
    }
    if let firstV = try await reconstructionPseudo("OuterY.Wide.firstV") {
        #expect(firstV.contains("return self.v1"))
        #expect(!firstV.contains("self.w1"))       // never OuterX's
    }
}

@Test func resolvesSameSimpleNameClassesThroughQualifiedKeyIfPresent() async throws {
    // The same collision on the CLASS/POINTER (x20) path, which resolves its self
    // type from the demangled name rather than by register decomposition. Two
    // nested `Holder` classes share a simple key, so each getter must reach its OWN
    // layout through the qualified key — never the other's fields, never declining.
    if let total = try await reconstructionPseudo("BoxA.Holder.total") {
        #expect(total.contains("return (self.first + self.second)"))
        #expect(!total.contains("self.alpha"))
        #expect(!total.contains("self.gamma"))
    }
    if let sum = try await reconstructionPseudo("BoxB.Holder.sum") {
        #expect(sum.contains("self.alpha"))
        #expect(sum.contains("self.gamma"))
        #expect(!sum.contains("self.first"))
        #expect(!sum.contains("self.second"))
    }
}

@Test func namesEnumTagCheckInBranchIfPresent() async throws {
    // A switch's enum-tag check in a structured `if` names the enum case
    // (`arg0 == Direction.east`) rather than a raw masked register. Case index 1
    // (`.east`) is the regression case: `(tag & 0xff) == 1` used to be excluded
    // from naming as a Bool truthiness test.
    if let tally = try await reconstructionStructured("DirectionTally") {
        #expect(tally.contains("Direction.east"))
        #expect(!tally.contains("(w8 & 0xff) == 1"))
    }
}

@Test func keepsGenuineTrapsUnfoldedIfPresent() async throws {
    // Adversarial: a `precondition` is not an overflow check — at -O it lowers to
    // a raw `brk` reached by a signed compare (`b.lt`), which the fold must NOT
    // eat. The trap stays visible.
    let optFixture = "Fixtures/Sample/libReconstruction.opt.dylib"
    if let precond = try await reconstructionStructured("requirePositive", in: optFixture) {
        #expect(precond.contains("trap()"))
    }
    // At -Onone the same precondition is a `_assertionFailure` call — also kept.
    if let precond = try await reconstructionStructured("requirePositive") {
        #expect(precond.contains("trap()") || precond.contains("assertionFailure"))
    }
}

// MARK: - Unfiltered whole-binary disassembly (llvm-objdump path)

@Test func disassemblesAWholeDylibUnfilteredIfPresent() async throws {
    // Regression: the unfiltered path shells out to `llvm-objdump`, whose address
    // column is RIGHT-ALIGNED. A dylib based near zero therefore prints
    // `     b60:\tsub …` — leading whitespace the instruction parser used to feed
    // straight into an all-hex-digits test, which every such line failed. The
    // result was a silent empty parse rendering "// No functions matched." on a
    // binary that disassembled fine under `--function`.
    //
    // Every other test in this file passes a `functionFilter`, which takes the
    // in-process Capstone path instead — which is precisely why this survived.
    // This test exists to exercise the objdump path at all.
    guard FileManager.default.fileExists(atPath: reconstructionFixture) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: reconstructionFixture)
    }

    #expect(!functions.isEmpty, "unfiltered disassembly of a low-based dylib recovered nothing")
    // Not merely non-empty: the whole binary, not one stray function that
    // happened to sit at a wide address.
    #expect(functions.count > 100)
    #expect(functions.contains { ($0.demangledName ?? $0.symbol).contains("isPositive") })
    // Addresses parsed from the right-aligned column must be the real ones.
    #expect(functions.allSatisfy { fn in fn.instructions.allSatisfy { insn in insn.address > 0 } })
}

// MARK: - Loop structuring honesty

/// A `continue outer` gives the INNER loop a second exit, so it is multi-exit.
/// Such a loop now FOLDS into an explicit `while (true)` whose body is bounded to
/// exactly the loop's blocks, with the back-edge as `continue` and every exit
/// leaving by an explicit `goto`. No exit is chosen as the fall-out, so nothing is
/// classified and the rendering cannot misrepresent the control flow.
///
/// (This previously asserted the loop must NOT fold — consciously updated when
/// multi-exit folding landed. The honesty bar it guards is unchanged and is now
/// checked directly below: every goto must resolve.)
@Test func foldsMultiExitLoopWithoutDanglingGotoIfPresent() async throws {
    guard let s = try await reconstructionStructured("nestedLabelledContinue") else { return }
    // Both loops are explicit now; nothing is left as a bare labelled header.
    #expect(s.contains("while (true)"))
    #expect(!s.contains("// loop header"))
    // Back-edges become `continue`.
    #expect(s.contains("continue"))
    // Structurally balanced.
    #expect(s.filter { $0 == "{" }.count == s.filter { $0 == "}" }.count)
    // THE correctness bar: every `goto loc_X` resolves to an emitted `loc_X:`
    // label. Folding removes a loop's `// loop header` line, so a back-edge that
    // does not register its target would dangle — that regression is pinned here.
    #expect(danglingGotoTargets(in: s).isEmpty)
    // And no label is defined twice: the non-rotated path re-enters the header
    // block, so the `while` line's label must not be repeated inside the body.
    #expect(duplicateLabels(in: s).isEmpty)
}

/// Structural invariants across EVERY fixture function, not one hand-picked shape.
/// Multi-exit loops fold into `while (true)` and one exit may be promoted to
/// `break`; both rewrites move blocks around, so the guarantees that keep the
/// output honest are checked over the whole corpus:
///   * every `goto loc_X` resolves to an emitted `loc_X:` label,
///   * no label is defined twice,
///   * braces balance.
/// A regression in loop folding or `break` promotion shows up here even when no
/// single fixture was written to target it.
@Test func structuredOutputKeepsItsInvariantsAcrossFixturesIfPresent() async throws {
    guard let all = try await reconstructionStructured("Reconstruction") else { return }
    #expect(danglingGotoTargets(in: all).isEmpty)
    #expect(duplicateLabels(in: all).isEmpty)
    #expect(all.filter { $0 == "{" }.count == all.filter { $0 == "}" }.count)
}

/// Labels defined more than once within the rendered output.
private func duplicateLabels(in structured: String) -> [String] {
    var seen = Set<String>(), duplicated: [String] = []
    for line in structured.split(separator: "\n", omittingEmptySubsequences: false) {
        let text = line.trimmingCharacters(in: .whitespaces)
        guard text.hasPrefix("loc_"), let colon = text.firstIndex(of: ":") else { continue }
        let label = String(text[text.startIndex ..< colon])
        if !seen.insert(label).inserted { duplicated.append(label) }
    }
    return duplicated
}

/// Goto targets in `structured` output that no emitted label defines.
private func danglingGotoTargets(in structured: String) -> Set<String> {
    var used = Set<String>(), defined = Set<String>()
    for line in structured.split(separator: "\n", omittingEmptySubsequences: false) {
        let text = line.trimmingCharacters(in: .whitespaces)
        if let range = text.range(of: "goto ") {
            let target = text[range.upperBound...].prefix { $0 == "_" || $0.isHexDigit || $0.isLetter }
            if target.hasPrefix("loc_") { used.insert(String(target)) }
        }
        if text.hasPrefix("loc_"), let colon = text.firstIndex(of: ":") {
            defined.insert(String(text[text.startIndex ..< colon]))
        }
    }
    return used.subtracting(defined)
}

// MARK: - Indirect results (the x8 result buffer)

private let indirectFixture = "Fixtures/Sample/libIndirect.dylib"

/// Soundness: a function that returns through the caller's x8 buffer leaves a
/// STALE value in x0 at its `ret` (its first argument, usually). That register
/// is never its result, so it must not print `return arg0`. The memberwise
/// initializers of every struct wider than four words are the clearest
/// specimens: five stores through x8, then `ret` with x0 untouched.
@Test func declinesStaleRegisterReturnOfIndirectResultIfPresent() async throws {
    for fixture in [reconstructionFixture, "Fixtures/Sample/libReconstruction.resilient.dylib"] {
        guard let wide = try await reconstructionPseudo("OuterY.Wide.init", in: fixture) else { continue }
        #expect(!wide.contains("return arg0"), "stale x0 printed as the result in \(fixture)")
        #expect(wide.contains("return Reconstruction.OuterY.Wide(v1: arg0, v2: arg1, v3: arg2, v4: arg3, v5: arg4)"))
    }
    // A resilient module returns even a two-`Double` struct through x8; the
    // values are the floating-point arguments, not x0.
    guard let point = try await reconstructionPseudo("Point.init", in: "Fixtures/Sample/libSample.dylib") else { return }
    #expect(point.contains("return Sample.Point(x: arg0, y: arg1)"))
    #expect(!point.contains("return arg0"))
}

/// Stores through x8 that cover the result type's complete stored-property
/// layout reconstruct field-wise: register stores at -Onone, pair/vector stores
/// (with literal-pool and `dup`-replicated constants) at -O.
@Test func recoversFieldwiseIndirectStructReturnIfPresent() async throws {
    guard let onone = try await reconstructionPseudo("Wide5.init", in: indirectFixture) else { return }
    #expect(onone.contains("return Indirect.Wide5(a: arg0, b: arg1, c: arg2, d: arg3, e: arg4)"))

    guard let pair = try await reconstructionPseudo(
        "IntPair.init", in: "Fixtures/Sample/libReconstruction.resilient.dylib") else { return }
    #expect(pair.contains("return Reconstruction.IntPair(a: arg0, b: arg1)"))

    guard let constant = try await reconstructionPseudo(
        "constantWide", in: "Fixtures/Sample/libIndirect.opt.dylib") else { return }
    #expect(constant.contains("return Indirect.Wide5(a: 1, b: 2, c: 3, d: 4, e: 5)"))

    guard let replicated = try await reconstructionPseudo(
        "otherWide", in: "Fixtures/Sample/libIndirect.opt.dylib") else { return }
    #expect(replicated.contains("return Indirect.Wide5(a: 9, b: 9, c: 9, d: 9, e: 9)"))
}

/// At -Onone the body calls the memberwise initializer into a temporary and
/// `memcpy`s the temporary into its own x8 buffer: the result IS the callee's
/// result, so the return is the call, and the copy is folded into it rather
/// than printed as a statement (or, worse, as `return memcpy(…)`).
@Test func recoversForwardedIndirectResultIfPresent() async throws {
    guard let make = try await reconstructionPseudo("makeWide", in: indirectFixture) else { return }
    #expect(make.contains("let r0 = Indirect.Wide5.init(a:b:c:d:e:)(arg0, arg1, arg2, arg3, arg4)"))
    #expect(make.contains("return r0"))
    #expect(make.components(separatedBy: "Indirect.Wide5.init(").count == 2)
    #expect(!make.contains("memcpy"))
    #expect(!make.contains("return arg0"))

    guard let constant = try await reconstructionPseudo("constantWide", in: indirectFixture) else { return }
    #expect(constant.contains("let r0 = Indirect.Wide5.init(a:b:c:d:e:)(1, 2, 3, 4, 5)"))
    #expect(constant.contains("return r0"))
    #expect(constant.components(separatedBy: "Indirect.Wide5.init(").count == 2)
}

/// Caller side: x8 pointed into the caller's frame when it called an x8-indirect
/// callee, so the frame slots under it hold that call's result and a later load
/// from one is a field of the result, not a stale local. The call is bound once
/// (`let r0 = …`) and each proven field read is `r0.field`: spelling the call
/// out at every read would show it executed once per field. At -Onone,
/// makeWide passes a frame buffer to its initializer; that local's reach
/// excludes makeWide's frame record, so its saved x29 survives. At -O the
/// linker folds `makeWide` and `Wide5.init` onto one body, and a
/// call to a folded address takes neither name nor either signature: it read
/// `let r0 = Indirect.Wide5.init(…)` for a call to `makeWide`. With no
/// signature the result has no type to lay out, so the -O sum declines.
@Test func readsIndirectCallResultFromFrameSlotIfPresent() async throws {
    guard let onone = try await reconstructionPseudo("wideSum", in: indirectFixture) else { return }
    #expect(onone.contains("Indirect.makeWide(arg0, arg1, arg2, arg3, arg4)"))
    #expect(onone.contains("return (r0.a + r0.e)"), "\(onone)")
    #expect(!onone.contains("return arg0"), "\(onone)")
    #expect(onone.components(separatedBy: "makeWide(").count == 2, "the call must render once: \(onone)")

    guard let opt = try await reconstructionPseudo(
        "wideSum", in: "Fixtures/Sample/libIndirect.opt.dylib") else { return }
    #expect(opt.contains("sub_") && opt.contains("(arg0, arg1, arg2, arg3, arg4)"), "\(opt)")
    #expect(!opt.contains("Wide5.init") && !opt.contains("makeWide"), "\(opt)")
    #expect(opt.contains("return ?"), "\(opt)")
    for fixture in [indirectFixture, "Fixtures/Sample/libIndirect.opt.dylib"] {
        let library = try #require(dlopen(fixture, RTLD_NOW | RTLD_LOCAL))
        defer { dlclose(library) }
        let address = try #require(dlsym(library, "$s8Indirect7wideSumyS2i_S4itF"))
        typealias Oracle = @convention(thin) (Int, Int, Int, Int, Int) -> Int
        #expect(unsafeBitCast(address, to: Oracle.self)(1, 2, 3, 4, 5) == 6)
    }
}

/// Negative: a field stored on only one path does not meet at the shared `ret`,
/// so that field is unprovable (`?`) while the fields every path stores keep
/// their values; the stale x0 is never printed.
@Test func declinesIndirectFieldStoredOnOnePathIfPresent() async throws {
    guard let opt = try await reconstructionPseudo(
        "wideMaybeSet", in: "Fixtures/Sample/libIndirect.opt.dylib") else { return }
    #expect(opt.contains("return Indirect.Wide5(a: ?, b: 0, c: 0, d: 0, e: 0)"))
    #expect(!opt.contains("return arg0"))

    guard let onone = try await reconstructionPseudo("wideMaybeSet", in: indirectFixture) else { return }
    #expect(onone.contains("let r0 = Indirect.Wide5.init(a:b:c:d:e:)(0, 0, 0, 0, 0)"))
    #expect(onone.contains("return Indirect.Wide5(a: ?, b: r0.b, c: r0.c, d: r0.d, e: r0.e)"))
    #expect(!onone.contains("return arg0"))
}

/// A generic result written by its own copy witness is the buffer, never
/// the argument in x0 (CopyResultTests). A result with no stored-property
/// layout (an existential) explicitly declines its result.
@Test func declinesEscapedOrUnlaidOutIndirectResultIfPresent() async throws {
    guard let generic = try await reconstructionPseudo("identity<", in: indirectFixture) else { return }
    #expect(generic.contains("return result"))
    #expect(!generic.contains("return arg0"))
    for fixture in [indirectFixture, "Fixtures/Sample/libIndirect.opt.dylib"] {
        guard let existential = try await reconstructionPseudo("asAny", in: fixture) else { continue }
        #expect(existential.contains("return ?"), "existential result should decline in \(fixture)")
        #expect(!existential.contains("return arg0"))
    }
}

private struct NativeWide5Result {
    var a, b, c, d, e: Int
}

/// The optimized helper's complete body proves a=7, leaving b...e at zero.
/// The unoptimized body remains unsupported and must decline. Neither may
/// return the stale all-zero initializer. Five Int words use an x8 result.
@Test func declinesIndirectResultCopiedFromAnEscapedLocalIfPresent() async throws {
    for fixture in [indirectFixture, "Fixtures/Sample/libIndirect.opt.dylib"] {
        guard let escaped = try await reconstructionPseudo("escapedWide", in: fixture) else { continue }
        let library = try #require(dlopen(fixture, RTLD_NOW | RTLD_LOCAL))
        defer { dlclose(library) }
        let address = try #require(dlsym(library, "$s8Indirect11escapedWideAA5Wide5VyF"))
        let native = unsafeBitCast(address, to: (@convention(thin) () -> NativeWide5Result).self)()
        let fields: [Int] = [native.a, native.b, native.c, native.d, native.e]
        let expected: [Int] = [7, 0, 0, 0, 0]
        #expect(fields == expected)
        if fixture.hasSuffix(".opt.dylib") {
            #expect(escaped.contains("return Indirect.Wide5(a: 7, b: 0, c: 0, d: 0, e: 0)"))
        } else {
            #expect(!escaped.contains("return Indirect.Wide5"), "stale local printed as the result in \(fixture)")
        }
        #expect(!escaped.contains("return arg0"))
    }
}

/// A callee's result partially overwritten afterwards is neither the call nor a
/// set of plain stores. The optimized callee preserves its frame, so untouched
/// fields are read back from its result. At -Onone, an initializer receives a
/// local with no proven extent, which still cannot reach otherWide's frame
/// record, so otherWide keeps x29 and the fields are read back too.
@Test func recoversPartiallyOverwrittenIndirectResultIfPresent() async throws {
    for fixture in [indirectFixture, "Fixtures/Sample/libIndirect.opt.dylib"] {
        guard let modified = try await reconstructionPseudo("modifiedWide", in: fixture) else { continue }
        let library = try #require(dlopen(fixture, RTLD_NOW | RTLD_LOCAL))
        defer { dlclose(library) }
        let address = try #require(dlsym(library, "$s8Indirect12modifiedWideyAA5Wide5VSiF"))
        let native = unsafeBitCast(address, to: (@convention(thin) (Int) -> NativeWide5Result).self)(41)
        let fields: [Int] = [native.a, native.b, native.c, native.d, native.e]
        let expected: [Int] = [41, 9, 9, 9, 9]
        #expect(fields == expected)
        #expect(modified.components(separatedBy: "Indirect.otherWide(").count == 2)
        #expect(modified.contains("let r0 = Indirect.otherWide("), "in \(fixture)")
        #expect(modified.contains("return Indirect.Wide5(a: arg0, b: r0.b, c: r0.c, d: r0.d, e: r0.e)"), "in \(fixture)")
        #expect(!modified.contains("return arg0"))
    }
}

/// A payload enum wider than four scalars returns through x8: its tag byte
/// store names the case exactly (the static enum-layout oracle), and a payload
/// case's words come from its declared tuple type.
@Test func namesIndirectPayloadEnumCasesIfPresent() async throws {
    for fixture in [indirectFixture, "Fixtures/Sample/libIndirect.opt.dylib"] {
        guard let box = try await reconstructionPseudo("makeBox", in: fixture) else { continue }
        #expect(box.contains("return Indirect.Shape4.box(arg0, arg1, arg2, arg3)"), "in \(fixture)")
        guard let empty = try await reconstructionPseudo("emptyShape", in: fixture) else { continue }
        #expect(empty.contains("return Indirect.Shape4.empty"), "in \(fixture)")
    }
    // Negative: a `String` payload spans two words, so the tuple's scalar arity
    // is not what the store count says; the case is not spelled out.
    guard let tagged = try await reconstructionPseudo("makeTagged", in: indirectFixture) else { return }
    #expect(tagged.contains("return ?"))
    #expect(!tagged.contains("return Indirect."))
}

// MARK: - Copy-on-write

/// `swift_isUniquelyReferenced_nonNull_native` returns a Bool, not its
/// argument. Read through like a retain, a `-> Bool` CoW method rendered
/// `return self.storage`, and the uniqueness branch tested a bit of the
/// storage pointer (`if (bit 0 of self.storage clear)`).
@Test func rendersTheUniquenessCheckAsABoolIfPresent() async throws {
    let fixture = "Fixtures/Sample/libCow.dylib"
    guard let unique = try await reconstructionPseudo("CowBox.isUnique", in: fixture) else { return }
    #expect(unique.contains("return isKnownUniquelyReferenced(self.storage)"), Comment(rawValue: unique))
    #expect(!unique.contains("return self.storage"))

    guard let functions = try await withStableDependencies({
        try await Disassembler(preset: .default).disassemble(path: fixture, functionFilter: "CowBox.append")
    }) as [DisassembledFunction]? else { return }
    let append = functions.map { $0.renderStructured() }.joined(separator: "\n")
    #expect(append.contains("if (!isKnownUniquelyReferenced(self.storage)) {"), Comment(rawValue: append))
    #expect(!append.contains("bit 0 of self.storage"))
    // A void runtime call (`swift_beginAccess`) has no result to read.
    #expect(!append.contains("(swift_beginAccess("), Comment(rawValue: append))
}

// MARK: - Vtable dispatch across same-named classes

/// The vtable index is keyed by simple name. With `Alpha.Node` and `Beta.Node`
/// in one image, first writer won the shared key, and `Beta.Node.work()`
/// rendered `return (SameName.Alpha.Node.launchMissiles() + self.count)`: both
/// calls attributed to the other class. A colliding name now declines.
@Test func doesNotDispatchThroughAnotherClassesVtableIfPresent() async throws {
    let fixture = "Fixtures/Sample/libSameName.dylib"
    guard let work = try await reconstructionPseudo("Beta.Node.work", in: fixture) else { return }
    #expect(work.contains("SameName.Beta.Node.work"), Comment(rawValue: work))
    #expect(!work.contains("Alpha"), Comment(rawValue: work))
    #expect(!work.contains("launchMissiles"), Comment(rawValue: work))
}

// MARK: - Compare-and-branch read from text

private func structuredText(_ name: String, in fixture: String) async throws -> String? {
    guard FileManager.default.fileExists(atPath: fixture) else { return nil }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: fixture, functionFilter: name)
    }
    return functions.map { $0.renderStructured() }.joined(separator: "\n")
}

/// `cmn a, b` sets the flags from `a + b`, comparing a with -b. Read like
/// `cmp`, `if x == -1` (`cmn x0, #1; b.eq`) rendered `if (x0 == 1)`.
@Test func readsCmnAsAComparisonWithTheNegatedOperandIfPresent() async throws {
    let fixture = "Fixtures/Sample/libCompares.dylib"
    guard let minusOne = try await structuredText("Compares.onMinusOne", in: fixture) else { return }
    #expect(minusOne.contains("if (arg0 == -1) {"), Comment(rawValue: minusOne))
    guard let minusTen = try await structuredText("Compares.onMinusTen", in: fixture) else { return }
    #expect(minusTen.contains("if (arg0 != -10) {"), Comment(rawValue: minusTen))
}

/// `b.mi` after `cmn a, b` tests the sign of `a + b`. The text path rendered
/// `a < 0 // b`, which reads as a test of `a` alone.
@Test func readsMinusBranchAsTheSignOfTheSumIfPresent() async throws {
    let fixture = "Fixtures/Sample/libCompares.dylib"
    guard let text = try await structuredText("Compares.doubledSink", in: fixture) else { return }
    #expect(text.contains("+ 0x4000000000000000) < 0)"), Comment(rawValue: text))
    #expect(!text.contains("< 0 //"), Comment(rawValue: text))
}

/// One `bl sink` whose result feeds both the overflow check and the return:
/// spelled out at each use, it read as two calls (`if ((sink(arg0) + …) < 0)
/// … return (sink(arg0) << 1)`). Bound once, every use names the binding.
@Test func aReusedCallResultIsEvaluatedOnceIfPresent() async throws {
    let fixture = "Fixtures/Sample/libCompares.dylib"
    guard let text = try await structuredText("Compares.doubledSink", in: fixture) else { return }
    #expect(text.components(separatedBy: "Compares.sink(").count == 2, Comment(rawValue: text))
    #expect(text.contains("let r0 = Compares.sink(arg0)"), Comment(rawValue: text))
    #expect(text.contains("return (r0 << 1)"), Comment(rawValue: text))
}

/// A throw that falls into the normal epilogue shares its `ret` with the
/// return; per path into that `ret`, x21 tells them apart.
@Test func aThrowMergedIntoTheEpilogueStillThrowsIfPresent() async throws {
    guard let text = try await structuredText("untypedCall", in: "Fixtures/Sample/libMergedThrow.opt.dylib")
    else { return }
    #expect(text.contains("swift_willThrow(") , Comment(rawValue: text))
    #expect(text.contains("throw ?"), Comment(rawValue: text))
    #expect(text.contains("return r0") || text.contains("return MergedThrow.sink(arg0)"), Comment(rawValue: text))
    // The surviving path is normal only because x19 hands x21's entry value
    // back (`mov x19, x21` … `mov x21, x19`) once the throw path is set aside.
    #expect(!text.contains("machine_return()"), Comment(rawValue: text))
}

/// `swift_dynamicCast` returns whether the cast succeeded, not the value
/// (which goes to its dest buffer): `isInt<T>(_ a: T) -> Bool { a is Int }`
/// read `return (? as? Swift.Int)`, a Bool function returning an Optional
/// (`dynamiccast.swift`, ABI review item 6).
@Test func aDynamicCastsResultIsItsSuccessIfPresent() async throws {
    let path = "Fixtures/Sample/libDynamicCast.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let isInt = try #require(functions.first { $0.displayName.hasPrefix("DynamicCast.isInt") }).renderStructured()
    // The value is cast from the stack buffer that it was copied into.
    #expect(isInt.contains("initializeWithCopy value witness for A(buffer0, arg0)"), Comment(rawValue: isInt))
    #expect(isInt.contains("return ((buffer0 as? Swift.Int) != nil)"), Comment(rawValue: isInt))
    let isStr = try #require(functions.first { $0.displayName.hasPrefix("DynamicCast.isStr") }).renderStructured()
    #expect(isStr.contains("as? Swift.String) != nil)"), Comment(rawValue: isStr))
}

/// `swift_dynamicCastMetatype` casts a type, and its target metadata names
/// the instance type: `x as? C.Type` read `(x as? C)`, a cast of an object
/// (`dynamiccast.swift`).
@Test func aMetatypeCastIsSpelledAsOneIfPresent() async throws {
    let path = "Fixtures/Sample/libDynamicCast.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func render(_ name: String) throws -> String {
        try #require(functions.first { $0.displayName.hasPrefix("DynamicCast.\(name)") }).renderStructured()
    }
    let optional = try render("metaOptional")
    #expect(optional.contains("as? DynamicCast.MetaBase.Type)"), Comment(rawValue: optional))
    let forced = try render("metaForced")
    #expect(forced.contains("as! DynamicCast.MetaBase.Type)"), Comment(rawValue: forced))
    let test = try render("metaIs")
    #expect(test.contains("as? DynamicCast.MetaBase.Type)"), Comment(rawValue: test))
    // The object cast beside them is not a metatype's.
    let instance = try render("instanceOptional")
    #expect(!instance.contains("MetaBase.Type"), Comment(rawValue: instance))
}

@Test func onlyTheMetatypeHelpersSpellDotType() {
    let target = "type metadata accessor for M.C(0)"
    #expect(DisassembledFunction.swiftCastIdiom(callee: "swift_dynamicCastMetatype", arguments: ["x", target])
        == "(x as? M.C.Type)")
    #expect(DisassembledFunction.swiftCastIdiom(
        callee: "swift_dynamicCastMetatypeUnconditional", arguments: ["x", target, "0", "0", "0"])
        == "(x as! M.C.Type)")
    #expect(DisassembledFunction.swiftCastIdiom(callee: "swift_dynamicCastClass", arguments: ["x", target])
        == "(x as? M.C)")
    #expect(DisassembledFunction.swiftCastIdiom(
        callee: "swift_dynamicCastClassUnconditional", arguments: ["x", target, "0", "0", "0"])
        == "(x as! M.C)")
    // A target this cannot name stays the raw call.
    #expect(DisassembledFunction.swiftCastIdiom(callee: "swift_dynamicCastMetatype", arguments: ["x", "?"]) == nil)
}

/// `_unconditionallyBridgeFromObjectiveC` takes one word. Its name carries
/// `(extension in Foundation):`, which failed the identifier test and sent it
/// positional, so a thunk's other registers read as arguments: `-[OB setS:]`
/// rendered `(arg0, ?, arg0)` (`objcbridge.swift`).
@Test func aBridgeFromObjectiveCTakesOneWordIfPresent() async throws {
    let path = "Fixtures/Sample/libObjCBridge.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func render(_ selector: String) throws -> String {
        try #require(functions.first { $0.displayName.hasSuffix(" \(selector)]") }).renderStructured()
    }
    for (selector, bridged) in [("setName:", "String._unconditionallyBridgeFromObjectiveC(arg0)"),
                                ("setTags:", "Array._unconditionallyBridgeFromObjectiveC(arg0)"),
                                ("middle:s::", "String._unconditionallyBridgeFromObjectiveC(arg1)"),
                                ("first:::", "Array._unconditionallyBridgeFromObjectiveC(arg0)"),
                                ("first:::", "Set._unconditionallyBridgeFromObjectiveC(arg1)"),
                                ("optional::", "String._unconditionallyBridgeFromObjectiveC(arg0)"),
                                ("optional::", "Array._unconditionallyBridgeFromObjectiveC(arg1)")] {
        let text = try render(selector)
        #expect(text.contains(bridged), Comment(rawValue: text))
    }
}

/// An extension's module does not change a static member's layout, and an
/// instance member of a value type stays out of it: its `self` follows the
/// formals, and the leading layout would trim it.
@Test func anExtensionsStaticMemberIsLaidOutFromItsSignature() throws {
    let index = ClassTypeIndex(qualifiedClassNames: ["__C.NSString"])
    let bridge = "static (extension in Foundation):Swift.String._unconditionallyBridgeFromObjectiveC("
        + "Swift.Optional<__C.NSString>) -> Swift.String"
    let layout: Disassembler.SwiftArgumentLayout = try #require(Disassembler.swiftCallArgumentLayout(
        callee: bridge, enumCaseIndex: EnumCaseIndex(), classTypeIndex: index, anyContext: false))
    #expect(layout.slots.map(\.registers) == [1])
    #expect(layout.unplaced == 0)
    let instance = "(extension in Foundation):Swift.String._bridgeToObjectiveC() -> __C.NSString"
    #expect(Disassembler.swiftCallArgumentLayout(
        callee: instance, enumCaseIndex: EnumCaseIndex(), classTypeIndex: index, anyContext: true) == nil)
}

/// A setter's name prints no parameter list and its arity came from its body,
/// which a filtered run did not decode for a callee reached through a vtable:
/// `self.x.setter()` where the whole image read `self.x.setter(?)`, and at -O
/// `self.s.setter(?, <setter>)`, the `br x1` target as an argument
/// (`setterarity.swift`). A filtered and a whole-image run must agree on every
/// function.
@Test func filteredAndWholeImageRunsAgreeOnASettersArityIfPresent() async throws {
    for (level, path) in [("Onone", "Fixtures/Sample/libSetterArity.Onone.dylib"),
                          ("O", "Fixtures/Sample/libSetterArity.O.dylib")] {
        guard FileManager.default.fileExists(atPath: path) else { continue }
        let whole = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        let dispatching = whole.filter { $0.displayName.hasPrefix("SetterArity.Base.prop.setter")
            || $0.displayName.hasPrefix("SetterArity.Base.plain.setter")
            || $0.displayName.hasPrefix("SetterArity.Base.title.setter") }
        #expect(dispatching.count == 3, "\(level)")
        for function in dispatching {
            let text = function.renderStructured()
            #expect(text.contains(".setter("), Comment(rawValue: text))
            #expect(!text.contains(".setter()"), Comment(rawValue: text))
            #expect(!text.contains(", SetterArity."), Comment(rawValue: text))
        }
        for function in whole {
            let address = "0x" + String(function.startAddress, radix: 16)
            let filtered = try await withStableDependencies {
                try await Disassembler().disassemble(path: path, functionFilter: address)
            }
            let match = try #require(filtered.first { $0.startAddress == function.startAddress })
            #expect(match.renderStructured() == function.renderStructured(), "\(level) \(address)")
            #expect(match.renderPseudo() == function.renderPseudo(), "\(level) \(address)")
        }
    }
}

@Test func onlyASetterTakingItsValueFromX0IsLaidOut() {
    let index = ClassTypeIndex(qualifiedClassNames: ["M.C"])
    #expect(Disassembler.setterLayoutName("M.C.x.setter : Swift.Int", classTypeIndex: index)
        == "M.C.setter(Swift.Int) -> ()")
    #expect(Disassembler.setterLayoutName("static M.S.x.setter : Swift.Int", classTypeIndex: index)
        == "static M.S.setter(Swift.Int) -> ()")
    // A value type's: `self` may follow the value.
    #expect(Disassembler.setterLayoutName("M.S.x.setter : Swift.Int", classTypeIndex: index) == nil)
    // A subscript's takes its index too.
    #expect(Disassembler.setterLayoutName("M.C.subscript.setter : (Swift.Int) -> Swift.Int", classTypeIndex: index) == nil)
    #expect(Disassembler.setterLayoutName("M.C.x.getter : Swift.Int", classTypeIndex: index) == nil)
    // A stripped accessor names no property or type.
    #expect(Disassembler.setterLayoutName("M.C.setter", classTypeIndex: index) == nil)
}

/// A stripped binary's metadata names a vtable accessor by its kind alone
/// (`StrippedAccessor.Counter.getter`). A self dispatch to it is to some
/// property of self; read as `Owner.property.getter`, its type became the
/// property, `self.Counter = (self.Counter + 1)` (strippedaccessor.swift).
@Test func aStrippedAccessorNamesNoPropertyIfPresent() async throws {
    let path = "Fixtures/Sample/libStrippedAccessor.stripped.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let text = functions.map { $0.renderStructured() }.joined(separator: "\n")
    #expect(!text.contains("self.Counter"), Comment(rawValue: text))
    #expect(text.contains("self.(unknown).setter("), Comment(rawValue: text))
    #expect(Disassembler.namingItsProperty("Sample.Widget.setter", ownedBy: "Widget") == "Sample.Widget.(unknown).setter")
    #expect(Disassembler.namingItsProperty("Sample.Widget.label.setter", ownedBy: "Widget") == "Sample.Widget.label.setter")
    #expect(Disassembler.namingItsProperty("Sample.Widget.bump() -> Swift.Int", ownedBy: "Widget") == "Sample.Widget.bump() -> Swift.Int")
}

/// A self dispatch resolved to its class's implementation takes that body's
/// parameters (an override keeps the signature). In a stripped binary the
/// accessor has no signature, and positionally the getter dispatch read the
/// slot's own address, left in x0, as an argument (strippedaccessor.swift).
@Test func aSelfDispatchTakesItsImplementationsParametersIfPresent() async throws {
    let path = "Fixtures/Sample/libStrippedAccessor.stripped.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let text = functions.map { $0.renderStructured() }.joined(separator: "\n")
    #expect(!text.contains("getter(StrippedAccessor."), Comment(rawValue: text))
    #expect(text.contains(".getter()"), Comment(rawValue: text))
}

/// A vtable dispatch to self's own setter folds into an assignment of the
/// setter's parameter as its type travels: a String's two words, a Double in
/// d0. Read as x0 alone, `label = ""` rendered `self.label = 0` and `scale =
/// 0.5` the setter's own address left in x0 (setterfold.swift).
@Test func aSetterFoldTakesItsValueAsItsTypeTravelsIfPresent() async throws {
    let path = "Fixtures/Sample/libSetterFold.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func text(_ name: String) throws -> String {
        try #require(functions.first { $0.displayName.hasPrefix("SetterFold.Named.\(name)(") }).renderStructured()
    }
    #expect(try text("reset").contains("self.label = \"\""))
    #expect(try text("half").contains("self.scale = 0.5"))
    #expect(try text("seven").contains("self.count = 7"))
}

/// A String return is read from both of its words, x0 and x1: a literal they
/// spell, a String field of self, or the whole result of a call that itself
/// returns a String. Each rendered `return ?` before. A String? field read
/// back as a String (`nickname!`), the two words of a
/// call returning a struct that holds a String, and an Optional String stay
/// `return ?`; a pick between two literals is a ternary (stringreturns.swift).
@Test func aStringReturnIsReadFromBothWordsIfPresent() async throws {
    let path = "Fixtures/Sample/libStringReturns.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func text(_ name: String) throws -> String {
        try #require(functions.first { $0.displayName.hasPrefix("StringReturns.\(name)(") }).renderStructured()
    }
    #expect(try text("small").contains("return \"ok\""))
    #expect(try text("large").contains("return \"a literal longer than fifteen bytes\""))
    #expect(try text("Person.current").contains("return self.name"))
    // Kept across a call, the result is bound where the call runs. The sink
    // passes a local's address on, which reaches no prologue save, so the
    // callee-saved carrier registers survive it.
    let forward = try text("forward")
    #expect(forward.contains("let r0 = StringReturns.greeting()\n    StringReturns.sink()\n    return r0"),
            Comment(rawValue: forward))
    let library = try #require(dlopen(path, RTLD_NOW | RTLD_LOCAL))
    defer { dlclose(library) }
    let address = try #require(dlsym(library, "$s13StringReturns7forwardSSyF"))
    // Destroy the returned String before its library is unloaded.
    let nativeMatches = {
        let value = unsafeBitCast(address, to: (@convention(thin) () -> String).self)()
        return ["hi", "hihi", "hihihi"].contains(value)
    }()
    #expect(nativeMatches)
    // With nothing between, the call is the return, not also a statement.
    let fromLocal = try text("fromLocal")
    #expect(fromLocal.contains("return StringReturns.describe("), Comment(rawValue: fromLocal))
    #expect(!fromLocal.contains("    StringReturns.describe("), Comment(rawValue: fromLocal))
    for name in ["Person.forced", "inner", "maybe"] {
        let body = try text(name)
        #expect(body.contains("return ?"), Comment(rawValue: body))
    }
    // `Box.make()` is no String result, so the return does not use it: it
    // is not bound for a use that never renders.
    let either = try text("either")
    #expect(either.contains(#"return (arg0 ? "yes" : "no")"#), Comment(rawValue: either))
    let inner = try text("inner")
    #expect(!inner.contains("let r"), Comment(rawValue: inner))
}

/// -Onone returns a literal straight from its initializer, which now is
/// the return: `return "..."`, not `return Swift.String.init("...", 3, 1)`
/// (sample.swift's `Animal.speak()`).
@Test func aStringReturnedFromItsLiteralInitializerIsTheLiteralIfPresent() async throws {
    let path = "Fixtures/Sample/sample.debug"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler().disassemble(path: path, functionFilter: "speak")
    }
    let speak = try #require(functions.first { $0.displayName.hasPrefix("sample.Animal.speak(") }).renderStructured()
    #expect(speak.contains("return \"...\"") && !speak.contains("String.init"), Comment(rawValue: speak))
}

/// A String picked by a condition is a `csel` per word over one compare,
/// so each word is a select on the same condition: the pick is the ternary
/// of the two literals (`flag ? "yes" : "no"`), and a chain of picks nests.
/// Selects on two flag setters, or on `ne` and `eq` of one, mix two
/// Strings' words and stay `return ?` (stringselects.swift,
/// string_selects.s).
@Test func aStringPickedByAConditionIsATernaryIfPresent() async throws {
    let path = "Fixtures/Sample/libStringSelects.dylib"
    let asm = "Fixtures/Sample/libStringSelectsAsm.dylib"
    guard FileManager.default.fileExists(atPath: path), FileManager.default.fileExists(atPath: asm) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func text(_ name: String, in functions: [DisassembledFunction]) throws -> String {
        try #require(functions.first { $0.displayName.hasPrefix(name) }).renderStructured()
    }
    let either = try text("StringSelects.either(", in: functions)
    #expect(either.contains(#" ? "yes" : "no")"#), Comment(rawValue: either))
    let pick = try text("StringSelects.pick(", in: functions)
    #expect(pick.contains(#"return ((arg0 == 0) ? "zero" : ((arg0 != 1) ? "many" : "one"))"#), Comment(rawValue: pick))
    let picks = try await withStableDependencies { try await Disassembler().disassemble(path: asm) }
    for name in ["Picks.mixed(", "Picks.swapped("] {
        let body = try text(name, in: picks)
        #expect(body.contains("return ?") && !body.contains("\"yes\""), Comment(rawValue: body))
    }
}

/// A throwing function whose `ret` ends a block ending in a throwing call,
/// x21 proven zero into the call and untouched after it, hands on the
/// callee's outcome: `return try` the call's result, in x0, d0 or a
/// String's two words, or an expression of it. Each read an unresolved
/// exit. An x21 armed before the call or written after it, a result that
/// is not the call's, a callee that throws nothing, and a typed-throws
/// callee stay unresolved (throwforward.swift, throw_forward.s).
@Test func aThrowingForwardReturnsTryTheCallIfPresent() async throws {
    let path = "Fixtures/Sample/libThrowForward.dylib"
    let asm = "Fixtures/Sample/libThrowForwardAsm.dylib"
    guard FileManager.default.fileExists(atPath: path), FileManager.default.fileExists(atPath: asm) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let byHand = try await withStableDependencies { try await Disassembler().disassemble(path: asm) }
    func text(_ name: String, in functions: [DisassembledFunction]) throws -> String {
        try #require(functions.first { $0.displayName.hasPrefix(name) }).renderStructured()
    }
    for (requirement, call) in [("count", "Reader.count(?)"), ("ratio", "Reader.ratio(?)"), ("title", "Reader.title(self: ?)")] {
        let body = try text("protocol witness for ThrowForward.Source.\(requirement)()", in: functions)
        // The call is the return's, not also a statement of its own.
        #expect(body.contains("return try ") && body.components(separatedBy: call).count == 2
                && !body.contains("unresolved"), Comment(rawValue: body))
    }
    let shifted = try text("ThrowForward.Reader.shifted()", in: functions)
    #expect(shifted.contains("return try (") && shifted.contains("Reader.count(?) + 1)"), Comment(rawValue: shifted))
    #expect(try text("ThrowAsm.forward(", in: byHand).contains("return try ThrowAsm.risky(arg0)"))
    // A call before the forwarded one is bound where it runs.
    let combined = try text("ThrowAsm.combined(", in: byHand)
    #expect(combined.contains("let r0 = ThrowAsm.base(arg0)") && combined.contains("return try (ThrowAsm.risky(arg0) + r0)"),
            Comment(rawValue: combined))
    for name in ["ThrowAsm.armed(", "ThrowAsm.ignored(", "ThrowAsm.restored(", "ThrowAsm.clobbered(", "ThrowAsm.boxes("] {
        let body = try text(name, in: byHand)
        #expect(body.contains("unresolved Swift success/error exit") && !body.contains("return try"), Comment(rawValue: body))
    }
}

/// Two equal conditions that read memory are one condition only if nothing
/// wrote it between them. `self.flag != 0` compared on both sides of a store
/// through an argument, which may be self, spells the same and may not be:
/// x0 and x1 can come from different arms. A store, a store that may alias
/// and a call between the loads all stay `return ?`. Nothing between them is
/// the pick, and so is a condition on an argument, which no store reaches
/// (selectstore.swift, select_store.s).
@Test func aPickOnALoadDeclinesAcrossAWriteIfPresent() async throws {
    let path = "Fixtures/Sample/libSelectStore.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func text(_ name: String) throws -> String {
        try #require(functions.first { $0.displayName.hasPrefix("SelectStore.Box.\(name)(") }).renderStructured()
    }
    let steady = try text("steady")
    #expect(steady.contains(#"return ((self.flag != 0) ? "yes" : "no")"#), Comment(rawValue: steady))
    let argued = try text("argued")
    #expect(argued.contains(#"return (arg0 ? "yes" : "no")"#), Comment(rawValue: argued))
    for name in ["stored", "aliased", "called"] {
        let body = try text(name)
        #expect(body.contains("return ?") && !body.contains("\"yes\""), Comment(rawValue: body))
    }
}

/// A function signature specialization that rewrites self's parameter is
/// thin, so x20 at a call to it is no `self:`. `Arg[2] = Dead` of a two-formal
/// static drops the metatype, and the caller's value parked in x20 read as
/// its self. `Arg[0] = Dead` drops a formal, and self stays
/// (tfself.swift, tf_self.s).
@Test func aSpecializationThatRewritesSelfTakesNoSelfIfPresent() async throws {
    let path = "Fixtures/Sample/libTfSelf.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func text(_ name: String) throws -> String {
        try #require(functions.first { $0.displayName.hasPrefix(name) }).renderStructured()
    }
    let caller = try text("TfSelf.caller(")
    #expect(caller.contains("TfSelf.Maker.make(") && !caller.contains("self:"), Comment(rawValue: caller))
    let outer = try text("TfSelf.Box.outer(")
    #expect(outer.contains("self: arg0"), Comment(rawValue: outer))
    #expect(Disassembler.signatureSpecializationRewritesSelf(
        "merged function signature specialization <Arg[1] = Dead> of M.T.x.getter : Swift.Int"))
    #expect(!Disassembler.signatureSpecializationRewritesSelf("generic specialization <Swift.Int> of M.T.f(Swift.Int) -> ()"))
}

/// A no-payload enum held by address reads its tag through x20: a resilient
/// enum's members and any enum's witnesses. x20 unseeded, the compares and
/// the `csel`s built on them were unknown. Seeded, the tag is `self`, and it
/// compares with the case it spells at every optimization level, and -O and
/// -Osize's `csel` pairs are a String pick. A frozen
/// enum's x20 and a payload enum's first byte are neither, and neither is
/// x20 in a static witness, an initializer or a closure
/// (resilientself.swift, resilient_self.s).
@Test func aResilientEnumsSelfIsItsTagIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libResilientSelf.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else { return }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func text(_ name: String) throws -> String {
            try #require(functions.first { $0.displayName.hasPrefix(name) }, "\(level) \(name)").renderStructured()
        }
        let alpha = "(self == ResilientSelf.Mode.alpha)"
        let beta = "(self == ResilientSelf.Mode.beta)"
        let label = try text("ResilientSelf.Mode.label.getter")
        let isAlpha = try text("ResilientSelf.Mode.isAlpha.getter")
        #expect(isAlpha.contains("return \(alpha)"), "\(level): \(isAlpha)")
        if level == "Onone" {
            // A branch per case and a String joined in a frame slot: no pick.
            #expect(label.contains("return ?"), "\(level): \(label)")
        } else {
            #expect(label.contains("return (\(alpha) ? \"first\" : (\(beta) ? \"second\" : \"third\"))"), "\(level): \(label)")
        }
        let witness = try #require(functions.first {
            $0.symbol == "_$s13ResilientSelf3AsmOAA4KindA2aDP4peekSiyFTW" &&
                $0.displayName.hasPrefix("protocol witness for ResilientSelf.Kind.peek() -> Swift.Int")
        })
        let witnessComment = Comment(rawValue: level + " Asm.peek tag witness")
        try #require(witness.instructions.count == 2, witnessComment)
        let load = witness.instructions[0]
        let tail = witness.instructions[1]
        let detail = try #require(load.detail, witnessComment)
        try #require(detail.id == AARCH64_INS_LDRB && detail.operands.count == 2 &&
                     !detail.writeback && !detail.postIndex, witnessComment)
        let w0 = PhysReg(kind: .gpr, number: 0, widthBits: 32)
        let x20 = PhysReg(kind: .gpr, number: 20, widthBits: 64)
        try #require(detail.operands[0].operand.register == w0, witnessComment)
        let readsTag: Bool
        if case .memory(let base, nil, 0) = detail.operands[1].operand {
            readsTag = base == x20
        } else {
            readsTag = false
        }
        try #require(readsTag && tail.detail?.id == AARCH64_INS_RET && tail.controlFlow == .return,
                     witnessComment)
        let trace = ValueTracer().analyze(witness, entry: .swiftInstance(scalarArguments: [:]))
        let access = try #require(trace.selfFieldAccesses[load.address], witnessComment)
        try #require(trace.selfFieldAccesses.count == 1 && access.offset == 0 && access.bytes == 1 &&
                     !access.isWrite && !access.isAddressOf, witnessComment)
        #expect(trace.exitValues[tail.address] ==
                .binary(.bitAnd, .selfFieldValue(offset: 0), .immediate(0xff)), witnessComment)
        for body in [witness.renderStructured(), witness.renderPseudo()] {
            #expect(body.contains("return (self & 255)"), Comment(rawValue: level + ": " + body))
        }
        let rank = try text("ResilientSelf.Mode.rank(")
        #expect(rank.contains("self") && rank.contains("arg0"), "\(level): \(rank)")
        let none = try text("ResilientSelf.Payload.isNone.getter")
        #expect(!none.contains("self"), "\(level): \(none)")
        for name in ["protocol witness for static ResilientSelf.Kind.make", "protocol witness for ResilientSelf.Kind.init(seed",
                     "ResilientSelf.Asm.init(tag", "closure #1 () -> Swift.Int in ResilientSelf.Asm.boxed", "ResilientSelf.Fixed.peek(",
                     "ResilientSelf.Asm.overwrite(", "ResilientSelf.Asm.jump("] {
            let body = try text(name)
            #expect(!body.contains("self"), "\(level) \(name): \(body)")
        }
    }
}
