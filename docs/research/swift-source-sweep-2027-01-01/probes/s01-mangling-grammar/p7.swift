// Probe 7: the ObjC async completion-handler block implementation (Tz/TZ) and async_Main funclets.
import Foundation

// `allTasks` is -[NSURLSession getAllTasksWithCompletionHandler:] imported as async.
// The block implementation is a C function: x0 = the block, x1 = the NSArray.
@inline(never) public func countTasks(_ s: URLSession) async -> Int { await s.allTasks.count }
// -[NSURLSession flushWithCompletionHandler:]: the block takes nothing but itself.
@inline(never) public func flushIt(_ s: URLSession) async { await s.flush() }

@main struct Entry {
  static func main() async {
    let n = await countTasks(.shared)
    await flushIt(.shared)
    print(n)
  }
}
