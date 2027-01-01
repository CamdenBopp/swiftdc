// s06 probe 5: an async witness of another image's protocol, and a distributed actor (accessible function records).
import Distributed
struct Ticks: AsyncSequence, AsyncIteratorProtocol {
    typealias Element = Int
    var n: Int
    mutating func next() async -> Int? { n -= 1; return n < 0 ? nil : n }
    func makeAsyncIterator() -> Ticks { self }
}
distributed actor Greeter {
    typealias ActorSystem = LocalTestingDistributedActorSystem
    distributed func greet(_ name: String) -> String { "hello " + name }
    distributed func count(_ n: Int) async -> Int { n + 1 }
}
func drain() async -> Int { var s = 0; for await t in Ticks(n: 4) { s += t }; return s }
