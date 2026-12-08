// A control for sprint #126: `Near: RemoteBase` puts RemoteBase's table
// at word 1 of a Near table, as for a local base, but RemoteBase's
// descriptor is in libInheritedRemoteKit, so Near's requirement signature
// reaches it through an indirect pointer. swiftdc names no requirement
// there: `x.far() + 20` stays an unresolved call. TRUE: it calls
// RemoteBase requirement 0 (far) through word 1.
import InheritedRemoteKit

public protocol Near: RemoteBase {
    func near() -> Int
}

@inline(never) public func callFar<T: Near>(_ x: T) -> Int { x.far() + 20 }
