// A value type's method that takes `self` in x0, called with x0 holding a
// value the caller cannot name.
//
// setFirst: `a[0] = 5`. When the buffer is shared it calls the
// specialization `_ArrayBuffer<Int>._consumeAndCreateNew()`, whose formals
// list is empty: its `self`, the buffer, arrives in x0 (`mov x3, x0; ldr x1,
// [x0, #0x10]`). The caller's x0 is the buffer it loaded through `a`, a
// word no expression names, so the call has one argument shown as `?`.
@inline(never) public func setFirst(_ a: inout [Int]) { a[0] = 5 }
