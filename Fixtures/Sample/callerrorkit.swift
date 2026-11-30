// Sprint E02-a: the separately compiled throwing providers callerror.swift
// calls. Nothing of these bodies is visible to the caller: only their
// signatures say they are untyped `throws`.

public final class Failure: Error { public let code: Int; public init(_ c: Int) { code = c } }
public enum Coded: Error { case low, high }

@inline(never) public func providerOne(_ x: Int) throws -> Int { if x < 0 { throw Failure(1) }; return x &+ 1 }
@inline(never) public func providerTwo(_ x: Int) throws -> Int { if x < 0 { throw Failure(2) }; return x &+ 2 }
@inline(never) public func typedProvider(_ x: Int) throws(Coded) -> Int { if x < 0 { throw .low }; return x &+ 3 }
@inline(never) public func note(_ e: any Error) {}
@inline(never) public func plain(_ x: Int) -> Int { x &* 3 }
