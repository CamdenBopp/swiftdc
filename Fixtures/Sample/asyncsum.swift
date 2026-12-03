// A running total kept in the async frame across an await.
//
// sumStream: `var t = 0; for await v in s { t += v }; return t`. After
// each `next()` resumes, the funclet loads t and v from the frame, adds
// them with an overflow trap, and stores t back to its frame slot. That
// store is the loop's only effect.
//
// keep: stores its argument to the frame before an await and returns it
// after: a spill, with no arithmetic.
public func sumStream(_ s: AsyncStream<Int>) async -> Int {
    var t = 0
    for await v in s { t += v }
    return t
}

public func keep(_ x: Int) async -> Int {
    await Task.yield()
    return x
}
