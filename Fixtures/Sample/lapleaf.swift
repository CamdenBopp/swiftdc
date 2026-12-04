// A leaf whose lap keeps its state in registers and whose result is not
// known: it makes no call, and the block that returns is entered both
// from the loop and from the test that skips it, so the x0 there is not
// the loop's. Its lap still says what x0 and x8 become on every lap.
// The count is loaded from memory, so no pass for counters names it.
public func spin(_ a: Int, _ n: UnsafePointer<Int>) -> Int {
    var x = a &* 3; var c = n.pointee
    while c > 0 { x = (x &* 17) ^ c; c &-= 1 }
    return x
}
