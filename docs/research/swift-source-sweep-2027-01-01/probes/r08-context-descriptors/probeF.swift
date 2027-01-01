// Built -Onone -g: the driver adds -enable-anonymous-context-mangled-names,
// so each anonymous context carries its mangled name
// (AnonymousContextDescriptorFlags::HasMangledName).
private struct Hidden<T> {
    var t: T
    @inline(never) func g() -> T { t }
}
private class Cell {
    var n = 3
    func bump() -> Int { n &+ 1 }
}
public func useHidden(_ x: Int) -> Int { Hidden(t: x).g() &+ Cell().bump() }

public func maker() -> Any {
    struct Local { var q = 5; @inline(never) func f() -> Int { q } }
    return Local().f()
}
