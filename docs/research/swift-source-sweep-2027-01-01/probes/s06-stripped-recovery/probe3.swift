// s06 probe 3: a mostly public module. strip -x keeps the exported names, so under a quarter of the functions lose theirs.
public func api1(_ x: Int) -> Int { x &* 3 &+ 1 }
public func api2(_ x: Int) -> Int { x &* 4 &+ 2 }
public func api3(_ x: Int) -> Int { x &* 5 &+ 3 }
public func api4(_ x: Int) -> Int { x &* 6 &+ 4 }
public func api5(_ x: Int) -> Int { x &* 7 &+ 5 }
public func api6(_ x: Int) -> Int { x &* 8 &+ 6 }
public func api7(_ x: Int) -> Int { x &* 9 &+ 7 }
public func api8(_ x: Int) -> Int { x &* 10 &+ 8 }
public func api9(_ x: Int) -> Int { x &* 11 &+ 9 }
public func api10(_ x: Int) -> Int { x &* 12 &+ 10 }
public func api11(_ x: Int) -> Int { x &* 13 &+ 11 }
public func api12(_ x: Int) -> Int { x &* 14 &+ 12 }
public func api13(_ x: Int) -> Int { x &* 15 &+ 13 }
public func api14(_ x: Int) -> Int { x &* 16 &+ 14 }
public func api15(_ x: Int) -> Int { x &* 17 &+ 15 }
public func api16(_ x: Int) -> Int { x &* 18 &+ 16 }
public func api17(_ x: Int) -> Int { x &* 19 &+ 17 }
public func api18(_ x: Int) -> Int { x &* 20 &+ 18 }
public func api19(_ x: Int) -> Int { x &* 21 &+ 19 }
public func api20(_ x: Int) -> Int { x &* 22 &+ 20 }
public func api21(_ x: Int) -> Int { x &* 23 &+ 21 }
public func api22(_ x: Int) -> Int { x &* 24 &+ 22 }
public func api23(_ x: Int) -> Int { x &* 25 &+ 23 }
public func api24(_ x: Int) -> Int { x &* 26 &+ 24 }
public func api25(_ x: Int) -> Int { x &* 27 &+ 25 }
public func api26(_ x: Int) -> Int { x &* 28 &+ 26 }
public func api27(_ x: Int) -> Int { x &* 29 &+ 27 }
public func api28(_ x: Int) -> Int { x &* 30 &+ 28 }
public func api29(_ x: Int) -> Int { x &* 31 &+ 29 }
public func api30(_ x: Int) -> Int { x &* 32 &+ 30 }
public func api31(_ x: Int) -> Int { x &* 33 &+ 31 }
public func api32(_ x: Int) -> Int { x &* 34 &+ 32 }
public func api33(_ x: Int) -> Int { x &* 35 &+ 33 }
public func api34(_ x: Int) -> Int { x &* 36 &+ 34 }
public func api35(_ x: Int) -> Int { x &* 37 &+ 35 }
public func api36(_ x: Int) -> Int { x &* 38 &+ 36 }
public func api37(_ x: Int) -> Int { x &* 39 &+ 37 }
public func api38(_ x: Int) -> Int { x &* 40 &+ 38 }
public func api39(_ x: Int) -> Int { x &* 41 &+ 39 }
public func api40(_ x: Int) -> Int { x &* 42 &+ 40 }
public func api41(_ x: Int) -> Int { x &* 43 &+ 41 }
public func api42(_ x: Int) -> Int { x &* 44 &+ 42 }
public func api43(_ x: Int) -> Int { x &* 45 &+ 43 }
public func api44(_ x: Int) -> Int { x &* 46 &+ 44 }
public func api45(_ x: Int) -> Int { x &* 47 &+ 45 }
public func api46(_ x: Int) -> Int { x &* 48 &+ 46 }
public func api47(_ x: Int) -> Int { x &* 49 &+ 47 }
public func api48(_ x: Int) -> Int { x &* 50 &+ 48 }
public func api49(_ x: Int) -> Int { x &* 51 &+ 49 }
public func api50(_ x: Int) -> Int { x &* 52 &+ 50 }
public func api51(_ x: Int) -> Int { x &* 53 &+ 51 }
public func api52(_ x: Int) -> Int { x &* 54 &+ 52 }
public func api53(_ x: Int) -> Int { x &* 55 &+ 53 }
public func api54(_ x: Int) -> Int { x &* 56 &+ 54 }
public func api55(_ x: Int) -> Int { x &* 57 &+ 55 }
public func api56(_ x: Int) -> Int { x &* 58 &+ 56 }
public func api57(_ x: Int) -> Int { x &* 59 &+ 57 }
public func api58(_ x: Int) -> Int { x &* 60 &+ 58 }
public func api59(_ x: Int) -> Int { x &* 61 &+ 59 }
public func api60(_ x: Int) -> Int { x &* 62 &+ 60 }
protocol Visitor { func visit(_ n: Int) -> Int; var depth: Int { get } }
final class Walker: Visitor { var depth = 0; func visit(_ n: Int) -> Int { n &+ depth }; func step() { depth &+= 1 } }
enum Alpha { struct Inner: Visitor { var depth: Int { 1 }; func visit(_ n: Int) -> Int { n &+ 11 } } }
enum Beta { struct Inner: Visitor { var depth: Int { 2 }; func visit(_ n: Int) -> Int { n &* 22 } } }
func all() -> [any Visitor] { [Walker(), Alpha.Inner(), Beta.Inner()] }
public func drive(_ n: Int) -> Int { all().reduce(0) { $0 &+ $1.visit(n) &+ $1.depth } }
