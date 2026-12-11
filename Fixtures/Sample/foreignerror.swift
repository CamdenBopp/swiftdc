import Foundation

// An Objective-C method imported as throwing (sprint 204, F10-c). The
// caller passes the address of a zeroed stack slot as the error
// parameter, tests the method's own result for failure (zero for BOOL,
// nil for an object), and on failure loads the slot, bridges it with
// `_convertNSErrorToError` and throws:
//
//   str xzr, [sp]; mov x3, sp; bl objc_msgSend$perform:error:
//   mov x8, x0; ldr x0, [sp]; cbz w8, failure
//
// True behaviour: callPerform throws the NSError the method stored when
// it returns NO and returns normally otherwise. callProduce throws when
// the method returns nil and otherwise returns its integer value plus 1.
// callInspect never throws: its NSError** is data.
@inline(never) public func callPerform(_ worker: FEWorker, _ fail: Bool) throws {
    try worker.perform(fail)
}

@inline(never) public func callProduce(_ worker: FEWorker, _ fail: Bool) throws -> Int {
    try worker.produce(fail).intValue + 1
}

@inline(never) public func callInspect(_ worker: FEWorker) -> Bool {
    var error: NSError? = nil
    return worker.inspect(&error)
}
