// Which metadata arguments a generic function still takes when a class
// formal supplies some of them (IRGen's PolymorphicConvention and
// FulfillmentMap::searchNominalTypeMetadata). The arguments that remain
// follow the formals in parameter order, so the copy of a returned value
// goes through the value witnesses of the parameter it belongs to.
// Built at -Onone, -O and -Osize.
import Foundation

public final class Crate<T> {
    public var item: T
    public init(_ item: T) { self.item = item }
}

open class Trunk<T> {
    public init() {}
}
public final class Branch<T>: Trunk<T> {}

public final class Duo<T, V> {
    public init() {}
}

public struct Slip<T> {
    public var item: T
    public init(_ item: T) { self.item = item }
}

public enum Outer<T> {
    public final class Inner {
        public init() {}
    }
}

// Each body has its own shape, so LLVM merges none of them.
@inline(never) func note(_ n: Int) { print(n) }

// Crate<A> supplies A: x0 = c, x1 = &u, x2 = B's metadata.
@inline(never) public func afterCrate<T, U>(_ c: Crate<T>, _ u: U) -> U { note(1); return u }

// The source is the second formal and supplies B: x2 = A's metadata.
@inline(never) public func beforeCrate<T, U>(_ t: T, _ c: Crate<U>) -> T { note(1); note(2); return t }

// A class that may be a subclass keeps its superclass's argument:
// x2 = B's metadata, whatever class c really is.
@inline(never) public func afterTrunk<T, U>(_ c: Trunk<T>, _ u: U) -> U { note(1); note(2); note(3); return u }

// Both arguments of one class: x2 = C's metadata.
@inline(never) public func afterDuo<T, V, U>(_ d: Duo<T, V>, _ u: U) -> U { for i in 0 ..< 4 { note(i) }; return u }

// The parameter is inside a struct argument of the class: x2 = B's.
@inline(never) public func afterSlipCrate<T, U>(_ c: Crate<Slip<T>>, _ u: U) -> U { for i in 0 ..< 5 { note(i) }; return u }

// A tuple argument leads nowhere: A's metadata is passed in x2, B's in x3.
@inline(never) public func afterTupleCrate<T, U>(_ c: Crate<(T, Int)>, _ u: U) -> U { for i in 0 ..< 6 { note(i) }; return u }

// Two sources leave nothing to pass but C's.
@inline(never) public func afterTwoCrates<T, V, U>(_ a: Crate<T>, _ b: Crate<V>, _ u: U) -> U { for i in 0 ..< 7 { note(i) }; return u }

// An Objective-C generic class erases its arguments and supplies nothing:
// A's metadata is passed. Declined, since the place depends on that.
@inline(never) public func afterCache<K: AnyObject, U>(_ c: NSCache<K, K>, _ u: U) -> U { for i in 0 ..< 8 { note(i) }; return u }

// A class nested in a generic type supplies its parent's argument.
// Declined: the path through a parent is not followed.
@inline(never) public func afterInner<T, U>(_ c: Outer<T>.Inner, _ u: U) -> U { for i in 0 ..< 9 { note(i) }; return u }
