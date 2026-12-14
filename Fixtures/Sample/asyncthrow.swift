// A throwing async function whose rethrow and success return share one
// exit.
//
// checkCancel: `try Task.checkCancellation(); return x`. After the entry
// hop, the resume funclet calls checkCancellation with x21 zeroed. Where
// x21 is set it moves the error to x20; where it is not, it loads x from
// the context and zeroes x20. Both paths reach one `br` through
// ResumeParent: an async function returns its error in x20.
public func checkCancel(_ x: Int) async throws -> Int {
    try Task.checkCancellation()
    return x
}
