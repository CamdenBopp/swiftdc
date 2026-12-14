// Signature facts the analysis reads from a symbol's mangled name (its
// demangled node tree) rather than by parsing the printed name. Each
// declaration says what the printed-name parse read and the true behaviour.
// Built at -Onone and -O.

// A local class's deinit and deallocator declare no function type. The
// printed `__deallocating_deinit in Local #1 in EntitySignature.makeLocal()
// -> Swift.AnyObject` ends in the enclosing function's arrow, which the
// text parse took for the deallocator's result. True behaviour: the
// deallocator returns nothing.
public func makeLocal() -> AnyObject {
    final class Local { var x = 1; var y = 2 }
    return Local()
}

public enum Failure: Error { case insufficient }

// A final class's methods take self in x20. `withdraw` prints `throws`
// after its parameter list and `scaled` a generic clause with a `where`,
// and the text parse found no receiver type in either name, so a field
// read `x20[0x10]` instead of `self.balance`. True behaviour: both read
// and write `self.balance`.
public final class Account {
    public var balance: Int
    public init(balance: Int) { self.balance = balance }
    @inline(never) public func withdraw(_ amount: Int) throws -> Int {
        if amount > balance { throw Failure.insufficient }
        balance -= amount
        return balance
    }
    @inline(never) public func scaled<T>(_ factor: T) -> Int where T: BinaryInteger {
        balance &* Int(truncatingIfNeeded: factor)
    }
}

public struct Meter {
    public var raw: Int
    public init(raw: Int) { self.raw = raw }
    // A subscript getter: `Meter.subscript.getter : (Swift.Int) ->
    // Swift.Int`.
    public subscript(offset: Int) -> Int {
        @inline(never) get { raw &+ offset }
    }
    // An operator whose `<`/`>` the text parse's nesting scan counts as
    // brackets: `static EntitySignature.Meter.<|> infix(…) -> Swift.Int`
    // has no top-level arrow for it.
    @inline(never) public static func <|> (lhs: Meter, rhs: Int) -> Int { lhs.raw &* rhs &+ 1 }
}

infix operator <|>: AdditionPrecedence

extension Int {
    // An extension member of another module's type prints
    // `(extension in EntitySignature):Swift.Int.bumped(by:)`.
    @inline(never) public func bumped(by k: Int) -> Int { self &* 7 &+ k }
    // A caller whose own printed head the text parse rejected. At -O its
    // body is merged into `b tailExtension`, which computes the same thing
    // from the same registers. True behaviour: it returns that Int.
    @inline(never) public func viaTail(_ k: Int) -> Int { k.bumped(by: self) }
}

// Tail calls (-O: `b callee`) that forward one Int in x0. The text parse
// accepted only a callee head that is a plain qualified identifier, so
// none of these rendered a `return`. True behaviour: each returns its
// callee's Int.
@inline(never) public func tailSubscript(_ m: Meter, _ i: Int) -> Int { m[i] }
@inline(never) public func tailOperator(_ k: Int, _ m: Meter) -> Int { m <|> k }
@inline(never) public func tailExtension(_ x: Int, _ k: Int) -> Int { x.bumped(by: k) }
