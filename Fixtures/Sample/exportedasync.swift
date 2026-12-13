import Foundation

// An @objc async method is exported to Objective-C as a method taking a
// completion handler. The @objc thunk copies the block, starts a task
// that runs the native async function, and returns at once. The task's
// closure calls the block with the result (and nil error), or with the
// error (and a zero result); a throwing method's handler takes both.
// The handler parameter is nullable in the generated header, and the
// closure calls it only where it is not nil.
@objc public class Exporter: NSObject {
    @inline(never) @objc public func count(of text: String) async -> Int {
        await Task.yield()
        return text.count
    }

    @inline(never) @objc public func load(_ key: Int) async throws -> String {
        await Task.yield()
        if key < 0 { throw NSError(domain: "exporter", code: key) }
        return String(key)
    }

    @inline(never) @objc public func ping() async {
        await Task.yield()
    }
}
