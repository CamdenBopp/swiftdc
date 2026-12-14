import Testing
@testable import SwiftDecompilerCore

/// Sprint C09-a. A `@differentiable` function value is the original
/// function and its derivative functions, each a pair of words. Its
/// attribute was skipped like `@escaping`, so it was classed with an
/// ordinary two-word function value: direct, in registers, never through
/// x8. Nothing here can compile one (the toolchain has no
/// `_Differentiation`), so this holds the classification itself.
@Test(arguments: [
    "@differentiable(reverse) (Swift.Float) -> Swift.Float",
    "@differentiable(_forward) (Swift.Double) -> Swift.Double",
    "@differentiable(_linear) (Swift.Float) -> Swift.Float",
    "@differentiable (Swift.Float) -> Swift.Float",
    "@escaping @differentiable(reverse) (Swift.Float) -> Swift.Float",
    "@differentiable(reverse) @Sendable (Swift.Float) -> Swift.Float",
])
func aDifferentiableFunctionValueIsNotProvenDirect(type: String) {
    #expect(SwiftLowering.of(type) == .unknown, "\(type)")
    #expect(!SwiftLowering.of(type).isDirect, "\(type)")
}

/// The controls: an ordinary function value is two words in registers,
/// whatever other attributes it carries.
@Test(arguments: [
    "(Swift.Float) -> Swift.Float",
    "@escaping (Swift.Float) -> Swift.Float",
    "@Sendable (Swift.Int) -> Swift.Int",
    "@escaping @Sendable (Swift.Int) -> Swift.Int",
])
func anOrdinaryFunctionValueIsStillDirect(type: String) {
    #expect(SwiftLowering.of(type) == .direct, "\(type)")
}
