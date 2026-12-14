// The library half of backdeploy.swift: functions back-deployed before
// macOS 27. A client built for macOS 15 calls each through a
// back-deployment thunk (`…Twb`), which runs this library's body on 27 or
// later and its own emitted copy (`…TwB`) before.
@available(macOS 15.0, *)
@backDeployed(before: macOS 27.0)
public func tick() -> Int { 42 }

@available(macOS 15.0, *)
@backDeployed(before: macOS 27.0)
public func bump(_ p: UnsafeMutablePointer<Int>) -> Int {
    p.pointee &+= 1
    return p[1]
}
