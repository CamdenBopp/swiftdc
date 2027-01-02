// A class method called on a receiver that is not the function's own self:
// a parameter, a field of self, a field of a parameter, a call's result.
//
// The lowering, at -Onone, -O and -Osize alike:
//     ldr x8, [x0]          ; the receiver's isa
//     ldr x8, [x8, #slot]   ; the word its class keeps for the method
//     mov x20, x0
//     blr x8
// The slot is the one the receiver's declared class gives the method. The
// code that runs is whatever the receiver's own class put there: Animal's
// body for an Animal, Dog's override for a Dog. No instruction names
// Animal.sound's address.
//
// True behaviour (virtual_receiver_* below are the oracle):
//   onParameter(Dog())   == 3   (Dog.sound() is 2, plus 1; Animal.sound() is 1)
//   withArgument(Dog(), 5) == 11  (Dog.scaled doubles, plus 1; Animal's returns x)
//   Kennel(Dog()).heard() == 3
//   inKennel(Kennel(Dog())) == 3
//   onResult()           == 3   (make() returns a Dog)
//   marked(Dog())        == 9   (Dog.mark stores 9; Animal.mark stores 5)
//   Dog().parent()       == 2   (super.sound() is a direct `bl Animal.sound`)
//   Dog().own()          == 3   (a dispatch through self's own slot)

open class Animal {
    public final var legs = 0
    public init() {}
    open func sound() -> Int { 1 }
    open func scaled(_ x: Int) -> Int { x }
    open func mark() { legs = 5 }
}

open class Dog: Animal {
    open override func sound() -> Int { 2 }
    open override func scaled(_ x: Int) -> Int { x &* 2 }
    open override func mark() { legs = 9 }
    // The one direct call: `super` is static, so this is `bl Animal.sound`.
    @inline(never) open func parent() -> Int { super.sound() &+ 1 }
    // Through self's own slot.
    @inline(never) open func own() -> Int { sound() &+ 1 }
}

public final class Kennel {
    let resident: Animal
    public init(_ resident: Animal) { self.resident = resident }
    // The receiver is a field of self.
    @inline(never) public func heard() -> Int { resident.sound() &+ 1 }
}

// The receiver is a parameter.
@inline(never) public func onParameter(_ a: Animal) -> Int { a.sound() &+ 1 }
// The same with a formal.
@inline(never) public func withArgument(_ a: Animal, _ x: Int) -> Int { a.scaled(x) &+ 1 }
// The receiver is a field of a parameter.
@inline(never) public func inKennel(_ k: Kennel) -> Int { k.resident.sound() &+ 1 }
@inline(never) public func make() -> Animal { Dog() }
// The receiver is a call's result.
@inline(never) public func onResult() -> Int { make().sound() &+ 1 }
// What the callee stores is the override's to say.
@inline(never) public func marked(_ a: Animal) -> Int { a.mark(); return a.legs }

@_cdecl("virtual_receiver_parameter") public func oracleParameter() -> Int { onParameter(Dog()) }
@_cdecl("virtual_receiver_argument") public func oracleArgument() -> Int { withArgument(Dog(), 5) }
@_cdecl("virtual_receiver_field") public func oracleField() -> Int { Kennel(Dog()).heard() }
@_cdecl("virtual_receiver_held") public func oracleHeld() -> Int { inKennel(Kennel(Dog())) }
@_cdecl("virtual_receiver_result") public func oracleResult() -> Int { onResult() }
@_cdecl("virtual_receiver_marked") public func oracleMarked() -> Int { marked(Dog()) }
@_cdecl("virtual_receiver_parent") public func oracleParent() -> Int { Dog().parent() }
@_cdecl("virtual_receiver_own") public func oracleOwn() -> Int { Dog().own() }
