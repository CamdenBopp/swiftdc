// Probe 3: thunks and attributes whose printed name is another entity's.
import Foundation
import Distributed
import Observation

// ObjC async import: completion handler block implementation (Tz / TZ)
@inline(never) public func fetch(_ u: URL) async throws -> Int {
  let (d, _) = try await URLSession.shared.data(from: u)
  return d.count
}

// distributed actor: distributed thunk (TE), distributed accessor (TF), accessible function record
public distributed actor Greeter {
  public typealias ActorSystem = LocalTestingDistributedActorSystem
  // true behaviour: n*2 + 1 ; declared neither async nor throws
  public distributed func twice(_ n: Int, scale: Double) -> Int { n &* 2 &+ 1 }
}
@inline(never) public func callRemote(_ g: Greeter, _ n: Int) async throws -> Int { try await g.twice(n, scale: 1.5) }

// dynamic replacement (TI, TX, Tx)
public dynamic func dyn(_ a: Int, _ b: Double) -> Int { a &+ 1 }
@_dynamicReplacement(for: dyn(_:_:))
public func dynNew(_ a: Int, _ b: Double) -> Int { a &+ 2 }

// back deployment thunk / fallback (Twb / TwB)
@backDeployed(before: macOS 99.0)
@available(macOS 12.0, *)
public func backDep(_ a: Int, _ b: Double) -> Int { a &+ 3 }
@available(macOS 12.0, *)
@inline(never) public func callBack(_ a: Int) -> Int { backDep(a, 2.0) }

// init accessors and observers via @Observable
@Observable public final class Model { public var count = 1; public var name = "n" }
public final class Obs { public var v: Int = 0 { willSet { print(newValue) } didSet { print(oldValue) } } }
@inline(never) public func setObs(_ o: Obs, _ m: Model, _ k: Int) { o.v = k; m.count = k }

// method key paths (SE-0479)
public struct S { public var x: Int
  public func twice(_ k: Int) -> Int { x &* 2 &+ k }
}
@inline(never) public func kp() -> Any { \S.x }

// @objc thunks
public final class O: NSObject {
  @objc public dynamic func run(_ a: Int, with b: Double) -> Int { a &+ 4 }
  @objc public static func make(_ a: Int) -> O { O() }
  @objc public func later(_ a: Int) async -> Int { a &+ 5 }
}
