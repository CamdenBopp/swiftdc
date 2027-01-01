import Darwin
@inline(never) func seed(_ x: Int) -> Int { return x &* 7 &+ 1 }
@inline(never) func helper() -> Int { return topCounter &+ topName }   // direct read of main-file globals
var otherLazy = seed(5)                                                  // lazy: not in the main file
@inline(never) func readLazy() -> Int { return otherLazy }
@inline(never) func setOpt(_ x: Int32) { optind = x }                    // C global through the GOT
@inline(never) func getOpt() -> Int32 { return optind &+ opterr }
