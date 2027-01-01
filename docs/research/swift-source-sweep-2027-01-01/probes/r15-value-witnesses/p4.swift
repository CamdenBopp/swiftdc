// Probe 4 (-Osize): the SIL outliner's "outlined bridged method" helpers, which bridge the
// arguments and send the Objective-C message.
import Foundation

@inline(never) public func save(_ d: UserDefaults, _ name: String, _ key: String) {
    d.set(name, forKey: key)
}
@inline(never) public func save2(_ d: UserDefaults, _ a: String, _ b: String, _ k: String) {
    d.set(a, forKey: k)
    d.set(b, forKey: k)
}
@inline(never) public func load(_ d: UserDefaults, _ key: String) -> String {
    d.string(forKey: key) ?? ""
}
@inline(never) public func load2(_ d: UserDefaults, _ k1: String, _ k2: String) -> Int {
    (d.string(forKey: k1) ?? "").count + (d.string(forKey: k2) ?? "").count
}
@inline(never) public func drop(_ d: UserDefaults, _ key: String) {
    d.removeObject(forKey: key)
}
@inline(never) public func drop2(_ d: UserDefaults, _ a: String, _ b: String) {
    d.removeObject(forKey: a)
    d.removeObject(forKey: b)
}
