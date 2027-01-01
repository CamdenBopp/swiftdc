// Probe 6: enums whose value witness table is NOT an enum table. IRGen gives an @objc enum and a
// caseless enum one of the runtime's known tables (GenValueWitness.cpp getAddrOfKnownValueWitnessTable),
// which ends at +0x58: the word there is not getEnumTag.
import Foundation

@objc public enum Level: Int { case low, mid, high }
public enum Never2 {}
public enum Plain { case a, b, c }          // control: a real enum table

typealias TagReader = @convention(c) (UnsafeRawPointer, UnsafeRawPointer) -> UInt32

@inline(__always)
func callWordPastCommonTable(_ value: UnsafeRawPointer, _ type: Any.Type) -> UInt32 {
    let metadata = unsafeBitCast(type, to: UnsafeRawPointer.self)
    let table = metadata.load(fromByteOffset: -8, as: UnsafeRawPointer.self)
    let entry = table.load(fromByteOffset: 0x58, as: TagReader.self)
    return entry(value, metadata)
}

// True behaviour: calls whatever word follows Builtin.Int64's value witness table in libswiftCore. Not getEnumTag.
@inline(never) public func objcEnumSlot(_ value: UnsafeRawPointer) -> UInt32 { callWordPastCommonTable(value, Level.self) &+ 7 }
// True behaviour: calls whatever word follows the empty tuple's value witness table. Not getEnumTag.
@inline(never) public func emptyEnumSlot(_ value: UnsafeRawPointer) -> UInt32 { callWordPastCommonTable(value, Never2.self) &+ 9 }
// Control: Plain's own table is an enum table, so this is getEnumTag.
@inline(never) public func plainSlot(_ value: UnsafeRawPointer) -> UInt32 { callWordPastCommonTable(value, Plain.self) &+ 11 }
