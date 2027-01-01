// s06 probe 6: a vtable thunk (override that changes the ABI of the slot), and conformances of another image's types to an in-image protocol.
protocol Weighted { var weight: Int { get }; func heavier(than o: Int) -> Bool }
extension Int: Weighted { var weight: Int { self }; func heavier(than o: Int) -> Bool { self > o } }
extension String: Weighted { var weight: Int { count }; func heavier(than o: Int) -> Bool { count > o } }
class Base { func pick(_ x: Int) -> Int? { x > 0 ? x : nil } }
class Sub: Base { override func pick(_ x: Int) -> Int { x &+ 100 } }
func all() -> ([any Weighted], [Base]) { ([1, "two"], [Base(), Sub()]) }
