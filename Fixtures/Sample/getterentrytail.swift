// An instance property getter of another image, called while the caller's
// own formals are still in the argument registers. A getter declares no
// formal: from x0 it takes its `self`'s words, then the metadata and
// witness tables of its type's generic parameters, and nothing after them
// (swift/lib/IRGen/GenCall.cpp, SignatureExpansion::expandParameters: the
// formals, `self` last, then the generic signature).
//
// countOf, -Onone: `Array.count.getter` takes the array in x0 and String's
// metadata in x1.
//     str x2, [sp, ...] ; str x3, [sp, ...]     ; spills only
//     adrp x1 ; ldr x1, [x1, ...]               ; type metadata for String
//     bl Swift.Array.count.getter
// x2 and x3 still hold c and d as they arrived. True behaviour:
// xs.count &+ d. At -O and -Osize the getter is inlined.
//
// countOnly, -Onone: the same call with nothing left over: its list is
// the array and the metadata, and stays whole.
//
// parse, -O and -Osize: the slow path of `Int(s)` calls
// `_StringObject.sharedUTF8.getter`, which takes its two words in x0 and
// x1:
//     mov x0, x20 ; mov x1, x21 ; bl Swift._StringObject.sharedUTF8.getter
// x2 and x3 still hold b and c as they arrived. True behaviour:
// Int(s) ?? b.
//
// Mode, -Onone: the synthesized `Hashable._rawHashValue(seed:)` witness
// passes its seed on in x0, the register it arrived in, to the protocol
// extension's default:
//     bl (extension in Swift):Swift.Hashable._rawHashValue(seed:)
// That callee is laid out by position too and is no getter: the rule for
// a getter's list does not speak for it.
public enum Mode { case fast, slow }
@inline(never) public func countOf(_ xs: [String], _ b: Int, _ c: Int, _ d: Int) -> Int { xs.count &+ d }
@inline(never) public func countOnly(_ xs: [String]) -> Int { xs.count }
@inline(never) public func parse(_ s: String, _ b: Int, _ c: Int) -> Int { Int(s) ?? b }
