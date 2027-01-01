import Foundation
import CoreGraphics
// One class per field type: does the static layout size the first field, so
// that the second (`after`) gets a trusted offset? The compiler's own answer
// is the `direct field offset` global of `after`.
public final class T01 { var x: Range<Int> = 0..<1; var after = 0; public init() {} }
public final class T02 { var x: ClosedRange<Int> = 0...1; var after = 0; public init() {} }
public final class T03 { var x: Set<Int> = []; var after = 0; public init() {} }
public final class T04 { var x: [String: Int] = [:]; var after = 0; public init() {} }
public final class T05 { var x: CGFloat = 0; var after = 0; public init() {} }
public final class T06 { var x: CGRect = .zero; var after = 0; public init() {} }
public final class T07 { var x: CGPoint? = nil; var after = 0; public init() {} }
public final class T08 { var x: Data = Data(); var after = 0; public init() {} }
public final class T09 { var x: NSObject? = nil; var after = 0; public init() {} }
public final class T10 { var x: Result<Int, Error> = .success(1); var after = 0; public init() {} }
public final class T11 { var x: TimeInterval = 0; var after = 0; public init() {} }
public final class T12 { var x: Int8? = nil; var after = 0; public init() {} }
public final class T13 { var x: DispatchQueue? = nil; var after = 0; public init() {} }
public final class T14 { var x: Unmanaged<NSObject>? = nil; var after = 0; public init() {} }
public final class T15 { var x: UnsafeMutablePointer<Int>? = nil; var after = 0; public init() {} }
public final class T16 { var x: AnyHashable = 1; var after = 0; public init() {} }
public final class T17 { var x: Substring = ""; var after = 0; public init() {} }
public final class T18 { var x: String.Index? = nil; var after = 0; public init() {} }
public final class T19 { var x: Decimal = 0; var after = 0; public init() {} }
public final class T20 { var x: URL? = nil; var after = 0; public init() {} }
public final class T21 { var x: UUID = UUID(); var after = 0; public init() {} }
public final class T22 { var x: IndexPath = IndexPath(); var after = 0; public init() {} }
public final class T23 { var x: Duration = .zero; var after = 0; public init() {} }
public final class T24 { var x: ContiguousArray<Int> = []; var after = 0; public init() {} }
public final class T25 { var x: Error? = nil; var after = 0; public init() {} }
public final class T26 { var x: ObjectIdentifier? = nil; var after = 0; public init() {} }
public final class T27 { var x: KeyPath<T01, Int>? = nil; var after = 0; public init() {} }
public final class T28 { var x: NSRange = NSRange(); var after = 0; public init() {} }
public final class T29 { var x: CGSize? = nil; var after = 0; public init() {} }
public final class T30 { var x: Locale? = nil; var after = 0; public init() {} }
