// A string built in place: the buffer is a frame slot, set to its first
// piece by a store and then grown through its address, the receiver of
// each `append`. -O.
//
// sbLabel: `stp x8, x9, [sp, #…]` sets the buffer to "n=" (a small
// string: 0x3d6e and its discriminator word), then
// `append(description(n))`, `append("!")`, and the result is the buffer
// loaded back. True behaviour: returns "n=<n>!".
public func sbLabel(_ n: Int) -> String { "n=\(n)!" }

// sbSuffix: the argument's two words are stored to the frame, grown by
// `append("-suffix")` and loaded back. True behaviour: returns s +
// "-suffix".
public func sbSuffix(_ s: String) -> String {
    var out = s
    out += "-suffix"
    return out
}
