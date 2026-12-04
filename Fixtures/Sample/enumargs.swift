// A no-payload enum passed as a constant. The register holds the case's
// tag, its declaration index, not its raw value: `.south` (raw 4) is tag
// 2, so a call printed `use(2)` reads as `.east`, whose raw value is 2.
// The true arguments are named in each comment.
public enum Heading: Int {
    case north = 1, east = 2, south = 4, west = 8
}

nonisolated(unsafe) public var seen = 0

@inline(never) public func use(_ h: Heading) { seen &+= h.rawValue }
@inline(never) public func useBoth(_ k: Int, _ h: Heading) { seen &+= k &* h.rawValue }

// use(.south)
public func callSouth() { use(.south) }
// use(.west), then useBoth(5, .east)
public func callWestThenEast() {
    use(.west)
    useBoth(5, .east)
}
// An Int formal beside the enum keeps its number: useBoth(2, .north).
public func callTwoNorth() { useBoth(2, .north) }

// A returned constant case is its tag too. .east for true, .west for
// false: tags 1 and 3.
@inline(never) public func pick(_ flag: Bool) -> Heading { flag ? .east : .west }
// .north below zero, .south at zero, .west above: tags 0, 2 and 3.
@inline(never) public func sign(_ k: Int) -> Heading { k < 0 ? .north : (k == 0 ? .south : .west) }
// One arm is the parameter itself: h for true, .west (tag 3) for false.
@inline(never) public func keep(_ h: Heading, _ flag: Bool) -> Heading { flag ? h : .west }
