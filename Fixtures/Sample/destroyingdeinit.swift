// A class's two destructor entries. The destroying one (`M.C.deinit`)
// takes the object in x20, runs the body, releases the stored properties
// and returns the same object in x0 (SILGenDestructor.cpp,
// emitDestroyingDestructor). The deallocating one
// (`M.C.__deallocating_deinit`) calls it, frees the object and returns
// nothing. Built at -Onone, -O and -Osize.
import Foundation

public final class Box { public var v: Int; public init(_ v: Int) { self.v = v } }
@inline(never) public func log(_ n: Int) { print(n) }

// No body of its own: the destroying entry releases b and returns self.
public class Plain {
    public var b: Box
    public var n: Int
    public init(_ b: Box, _ n: Int) { self.b = b; self.n = n }
}

// log(7), then the release, then self.
public class Logged {
    public var b: Box
    public var n: Int
    public init(_ b: Box, _ n: Int) { self.b = b; self.n = n }
    deinit { log(7) }
}

// The body reads a field of the object it is destroying: log(self.n).
public class Reads {
    public var b: Box
    public var n: Int
    public init(_ b: Box, _ n: Int) { self.b = b; self.n = n }
    deinit { log(n) }
}

// A subclass's destroying entry runs its body, then its superclass's
// destroying entry, releases its own field and returns the object.
public final class Sub: Logged {
    public var extra: Box
    public init(_ e: Box) { self.extra = e; super.init(e, 3) }
    deinit { log(9) }
}

// A generic class: the name has a parameter list, the entries are the same.
public final class Crate<T> {
    public var item: T
    public init(_ item: T) { self.item = item }
    deinit { log(11) }
}

// An Objective-C class has no destroying entry of this kind: its
// deallocating entry calls -[NSObject dealloc].
public final class Bridged: NSObject {
    public var b: Box
    public init(_ b: Box) { self.b = b }
    deinit { log(13) }
}

// Not a destructor: a method that returns nothing.
extension Plain {
    @inline(never) public func touch() { log(n) }
}
