// The base protocol of inheritedremote.swift, in its own module: a
// protocol requirement that names it from another image uses an indirect
// relative pointer (bit 0), which swiftdc declines to follow (#126).
public protocol RemoteBase {
    func far() -> Int
}
