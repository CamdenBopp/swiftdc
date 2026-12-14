// Sprints #228 (U02-a) and #229 (U02-b): awaiting an Objective-C method that
// imports as async.
//
// Lowering (all of -Onone, -O, -Osize): the caller stores a continuation
// context in its async frame, calls swift_continuation_init, builds a stack
// block whose invoke is the compiler's "@objc completion handler block
// implementation" thunk and whose one capture is the continuation, sends the
// message with that block in the completion slot, and tail-calls
// swift_continuation_await. The thunk stores its block arguments through the
// continuation's result pointer and calls swift_continuation_resume (or
// throwingResume / throwingResumeWithError). The caller's resume funclet
// reads the result out of its own frame.
//
// TRUE behaviour:
//   awaitName(l)  returns the NSString the handler was called with, bridged.
//   awaitLoad(l)  returns the bridged string, or throws the handler's NSError
//                 when it is non-nil.
//   awaitFetch(l) returns n + 32 for this provider: the Int handed to `done`.
//   awaitEarly(l) the block is argument 0 and `timeout` is argument 1.
//   awaitTwoBlocks(l, p) passes two blocks: x2 is the reabstracted `progress`
//                 closure (called twice here), x3 is the completion block.
//   awaitScale(l) passes 1.5 in d0 and the completion block in x2, although
//                 the block is the selector's second argument.
// Negative controls, where no await belongs to the send:
//   ordinaryCallback: the block is called 0..n times, synchronously.
//   storedHandler:    the block is stored and never called.
//   handBridge:       withCheckedContinuation with a Swift closure, a
//                     different shape (no completion thunk, a context box).
//   notABlock / notABlockScalar: the selector ends in completionHandler: and
//                     the argument is an object / an integer.
//
// Build (LEVEL is -Onone, -O or -Osize):
//   xcrun clang -c -fobjc-arc -O1 Loader.m -o Loader.o
//   xcrun swiftc LEVEL -parse-as-library -emit-library -module-name CC \
//     -import-objc-header Loader.h repro.swift Loader.o -o libcc<LEVEL>.dylib
import Foundation

public func awaitName(_ l: CCLoader) async -> String {
    await l.name()
}

public func awaitLoad(_ l: CCLoader) async throws -> String {
    try await l.load()
}

public func awaitFetch(_ l: CCLoader) async -> Int {
    await l.fetch(5)
}

public func awaitEarly(_ l: CCLoader) async -> Int {
    await l.early(timeout: 3)
}

public func awaitTwoBlocks(_ l: CCLoader, _ progress: @escaping (Int) -> Void) async -> Int {
    await l.run(progress)
}

public func awaitScale(_ l: CCLoader) async -> Int {
    await l.scale(1.5)
}

@inline(never)
public func ordinaryCallback(_ l: CCLoader, _ sink: @escaping (Int) -> Void) {
    l.each(4, callback: sink)
}

@inline(never)
public func storedHandler(_ l: CCLoader, _ sink: @escaping (Int) -> Void) {
    l.keep(completionHandler: sink)
}

public func handBridge(_ l: CCLoader) async -> Int {
    await withCheckedContinuation { (c: CheckedContinuation<Int, Never>) in
        l.each(1) { c.resume(returning: $0) }
    }
}

@inline(never)
public func notABlock(_ l: CCLoader, _ o: NSObject) {
    l.registerCompletionHandler(o)
}

@inline(never)
public func notABlockScalar(_ l: CCLoader) {
    l.note(withCompletionHandler: 7)
}
