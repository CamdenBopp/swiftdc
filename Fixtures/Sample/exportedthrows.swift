import Foundation

// A Swift method that throws, exported to Objective-C (sprint 206,
// F10-d). The @objc thunk takes an extra `NSError **` and translates:
// on a thrown error it stores the bridged NSError through the pointer
// when the pointer is not null, releases the Swift error, and returns
// the failure sentinel (nil for an object result, NO for `throws` with
// no result). -O, `check:error:`:
//
//   cbz w2, success            <- fail == false
//   … swift_allocError; swift_willThrow
//   cbz x20, no_slot           <- the error pointer
//   bl _convertErrorToNSError; str x21, [x20]
// success:
//   eor w0, w19, #1            <- YES unless it failed
//
// True behaviour: work(false) returns 41 boxed and leaves the slot
// alone; work(true) returns nil and stores the error if the slot is not
// null. check(false) returns YES; check(true) returns NO and stores.
enum ExportedFailure: Error { case requested }

@objc public class EXWorker: NSObject {
    @objc public func work(_ fail: Bool) throws -> NSNumber {
        if fail { throw ExportedFailure.requested }
        return 41
    }

    @objc public func check(_ fail: Bool) throws {
        if fail { throw ExportedFailure.requested }
    }
}
