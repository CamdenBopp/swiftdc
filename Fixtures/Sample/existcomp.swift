// Calls through the witness tables of a protocol-composition existential
// (sprint #142, G05-a). `any A & B` is an opaque container: three buffer
// words, the metadata at +0x18, then one table per protocol at +0x20,
// +0x28 in the canonical order the mangling prints, not the order the
// source wrote (`any Zed & Alpha` prints `Alpha & Zed`: Alpha's table at
// +0x20, Zed's at +0x28).
// TRUE: pq calls P.p then Q.q; za calls Zed.zz (times 3) and Alpha.aa;
// qp, written `Q & P`, calls Q.q (times 5) and P.p. The class-bound
// `AnyObject & P & Q` and `ObjCProto & Q` take their tables in registers
// and name nothing here. antP's `any Ant & P` holds AAKit.Ant's table at
// +0x20 and P's at +0x28 (existcompkit.swift); Ant's descriptor is in
// another image, so the composition's tables are unknown and nothing is
// named: neither call is P's.
import Foundation
import AAKit

public protocol P { func p() -> Int }
public protocol Q { func q() -> Int }
public protocol Zed { func zz() -> Int }
public protocol Alpha { func aa() -> Int }
@objc public protocol ObjCProto { func op() -> Int }

@inline(never) public func pq(_ x: any P & Q) -> Int { x.p() &+ x.q() }
@inline(never) public func za(_ x: any Zed & Alpha) -> Int { x.zz() &* 3 &+ x.aa() }
@inline(never) public func qp(_ x: any Q & P) -> Int { x.q() &* 5 &+ x.p() }
@inline(never) public func onlyZed(_ x: any Zed & Alpha) -> Int { x.zz() &+ 11 }
@inline(never) public func classBound(_ x: any AnyObject & P & Q) -> Int { x.p() &+ x.q() }
@inline(never) public func objcMix(_ x: any ObjCProto & Q) -> Int { x.q() }
@inline(never) public func antP(_ x: any Ant & P) -> Int { x.ant() &* 3 &+ x.p() }
