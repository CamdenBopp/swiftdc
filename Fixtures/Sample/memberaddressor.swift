// The mutable addressor of a variable that is a member of a type of
// another image, bound by its mangled name so one dylib shows the call a
// client of `public struct Cfg { public static var level = 3 }` makes. A
// static stored property's addressor is lowered as a global's and takes no
// parameter and no self, and it is mangled exactly as an instance
// property's own `unsafeMutableAddress` accessor is, which takes `self`
// (swift/lib/SIL/IR/SILDeclRef.cpp, Kind::GlobalAccessor:
// `mangleAccessorEntity(AccessorKind::MutableAddress, ..., /*isStatic*/
// false, ...)`). The name does not say which, and there is no body here.
//
// free3: at its first call x0, x1 and x2 still hold a, b and c as they
// arrived, and optimized code parks one of them in x20 across the call:
//     mov x20, x1 ; ... ; bl <lib.Cfg.level.unsafeMutableAddressor>
// True behaviour: *levelAddress = a; return *lazyLevelAddress &+ b &+ c.
//
// global3: the same shape on a global variable's addressor, which the
// name does prove takes nothing. True behaviour: *sharedAddress = a;
// return b &+ c.
//
// local3 and boxed3, -Onone: the two entities the one name shape covers,
// both in this image, so each has a body that settles it. `Local.level`
// is a static stored property: its addressor is `adrp x0; add x0; ret`
// and takes nothing. `Box.value` has its own `unsafeMutableAddress`
// accessor, which reads its `self` in x20 (`ldr x0, [x20, #0x10]`), and
// boxed3 puts the box there (`mov x20, x1`). Both symbols end in `vau`.
// True behaviour: Local.level = a, return b &+ c; *box.storage = a,
// return c. At -O and -Osize both addressors are inlined.
@_silgen_name("$s3lib3CfgV5levelSivau") func levelAddress() -> UnsafeMutablePointer<Int>
@_silgen_name("$s3lib3CfgV9lazyLevelSivau") func lazyLevelAddress() -> UnsafeMutablePointer<Int>
@_silgen_name("$s3lib6sharedSivau") func sharedAddress() -> UnsafeMutablePointer<Int>

@inline(never) public func free3(_ a: Int, _ b: Int, _ c: Int) -> Int {
    levelAddress().pointee = a
    return lazyLevelAddress().pointee &+ b &+ c
}
@inline(never) public func global3(_ a: Int, _ b: Int, _ c: Int) -> Int {
    sharedAddress().pointee = a
    return b &+ c
}

public struct Local { public static var level = 3 }
public final class Box {
    let storage = UnsafeMutablePointer<Int>.allocate(capacity: 1)
    public init() {}
    public var value: Int {
        unsafeAddress { UnsafePointer(storage) }
        unsafeMutableAddress { storage }
    }
}
@inline(never) public func local3(_ a: Int, _ b: Int, _ c: Int) -> Int {
    Local.level = a
    return b &+ c
}
@inline(never) public func boxed3(_ a: Int, _ box: Box, _ c: Int) -> Int {
    box.value = a
    return c
}
