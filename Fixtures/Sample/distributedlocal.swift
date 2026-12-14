import Distributed

// A distributed actor's method has two code entries (sprint 207, C09-c):
// the local implementation, `Greeter.greet(Int) -> Int`, and the
// distributed thunk, `distributed thunk Greeter.greet(Int) async throws
// -> Int`. A caller isolated to the actor calls the implementation
// directly. A caller outside calls the thunk, which asks
// `swift_distributed_actor_is_remote`: a local actor hops to its
// executor and calls the implementation, a remote one encodes the
// arguments and awaits the actor system's `remoteCall`.
//
// True behaviour: greet counts the call and returns n + 7. twice returns
// greet(n) + greet(n + 1) through the implementation. callGreet returns
// greet(1) through the thunk.
public distributed actor Greeter {
    public typealias ActorSystem = LocalTestingDistributedActorSystem
    var count = 0

    @inline(never) public distributed func greet(_ n: Int) -> Int {
        count += 1
        return n + 7
    }

    @inline(never) public distributed func twice(_ n: Int) -> Int {
        greet(n) + greet(n + 1)
    }
}

@inline(never) public func callGreet(_ greeter: Greeter) async throws -> Int {
    try await greeter.greet(1)
}
