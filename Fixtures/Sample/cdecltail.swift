// A `@_cdecl` function's C entry point is a thunk that branches to the
// Swift function: `_cdt_double: b CDeclTail.double(Int32) -> Int32`. The
// thunk has no Swift signature, and what it returns is what the Swift
// function returns: an Int32 for cdt_double, nothing for cdt_store.
public nonisolated(unsafe) var stored: Int32 = 0

@_cdecl("cdt_double")
public func double(_ x: Int32) -> Int32 { x &* 2 }

@_cdecl("cdt_store")
public func store(_ x: Int32) { stored = x }
