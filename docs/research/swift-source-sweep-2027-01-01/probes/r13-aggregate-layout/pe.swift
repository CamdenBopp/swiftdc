public protocol P { func p() -> Int }
public protocol Q { func q() -> Int }
public protocol CP: AnyObject { func cp() -> Int }
public final class K { var v = 1 }
public struct Inner { var a: Int64; var b: Int8 }
public struct Empty {}
public enum Dir { case n, s, e, w }
public enum MP2 { case a(K), b(K) }
public enum MP3 { case a(Int), b(Int) }
public indirect enum Tree { case leaf, node(Tree, Tree) }
public enum SP { case some(Int), n1, n2 }
public enum RefSP { case r(K), n1, n2 }
public enum One { case only(Int) }
public enum Big300 { case c0, c1, c2, c3, c4, c5, c6, c7, c8, c9, c10, c11, c12, c13, c14, c15, c16, c17, c18, c19, c20, c21, c22, c23, c24, c25, c26, c27, c28, c29, c30, c31, c32, c33, c34, c35, c36, c37, c38, c39, c40, c41, c42, c43, c44, c45, c46, c47, c48, c49, c50, c51, c52, c53, c54, c55, c56, c57, c58, c59, c60, c61, c62, c63, c64, c65, c66, c67, c68, c69, c70, c71, c72, c73, c74, c75, c76, c77, c78, c79, c80, c81, c82, c83, c84, c85, c86, c87, c88, c89, c90, c91, c92, c93, c94, c95, c96, c97, c98, c99, c100, c101, c102, c103, c104, c105, c106, c107, c108, c109, c110, c111, c112, c113, c114, c115, c116, c117, c118, c119, c120, c121, c122, c123, c124, c125, c126, c127, c128, c129, c130, c131, c132, c133, c134, c135, c136, c137, c138, c139, c140, c141, c142, c143, c144, c145, c146, c147, c148, c149, c150, c151, c152, c153, c154, c155, c156, c157, c158, c159, c160, c161, c162, c163, c164, c165, c166, c167, c168, c169, c170, c171, c172, c173, c174, c175, c176, c177, c178, c179, c180, c181, c182, c183, c184, c185, c186, c187, c188, c189, c190, c191, c192, c193, c194, c195, c196, c197, c198, c199, c200, c201, c202, c203, c204, c205, c206, c207, c208, c209, c210, c211, c212, c213, c214, c215, c216, c217, c218, c219, c220, c221, c222, c223, c224, c225, c226, c227, c228, c229, c230, c231, c232, c233, c234, c235, c236, c237, c238, c239, c240, c241, c242, c243, c244, c245, c246, c247, c248, c249, c250, c251, c252, c253, c254, c255, c256, c257, c258, c259, c260, c261, c262, c263, c264, c265, c266, c267, c268, c269, c270, c271, c272, c273, c274, c275, c276, c277, c278, c279, c280, c281, c282, c283, c284, c285, c286, c287, c288, c289, c290, c291, c292, c293, c294, c295, c296, c297, c298, c299 }
public struct Pair<T> { var x: T; var y: T }
public struct Wrapper { var k: K }
public struct Mixed { var a: Int8; var k: K?; var b: Bool }
public struct Fn2 { var f: () -> Void; var b: Bool }
public struct WeakBox { weak var k: K? }
public struct UnownedBox { unowned var k: K }
public struct Str2 { var s: String; var b: Bool }
public typealias FnT = (Int) -> Int

public final class C0 { var lead: Int8 = 1; var f: Inner?; var tail: Int8 = 2; init(f: Inner?) { self.f = f } }
public final class C1 { var lead: Int8 = 1; var f: Bool??; var tail: Int8 = 2; init(f: Bool??) { self.f = f } }
public final class C2 { var lead: Int8 = 1; var f: MP2; var tail: Int8 = 2; init(f: MP2) { self.f = f } }
public final class C3 { var lead: Int8 = 1; var f: MP2?; var tail: Int8 = 2; init(f: MP2?) { self.f = f } }
public final class C4 { var lead: Int8 = 1; var f: MP3; var tail: Int8 = 2; init(f: MP3) { self.f = f } }
public final class C5 { var lead: Int8 = 1; var f: MP3?; var tail: Int8 = 2; init(f: MP3?) { self.f = f } }
public final class C6 { var lead: Int8 = 1; var f: Tree; var tail: Int8 = 2; init(f: Tree) { self.f = f } }
public final class C7 { var lead: Int8 = 1; var f: Tree?; var tail: Int8 = 2; init(f: Tree?) { self.f = f } }
public final class C8 { var lead: Int8 = 1; var f: FnT; var tail: Int8 = 2; init(f: @escaping FnT) { self.f = f } }
public final class C9 { var lead: Int8 = 1; var f: ((Int) -> Int)?; var tail: Int8 = 2; init(f: ((Int) -> Int)?) { self.f = f } }
public final class C10 { var lead: Int8 = 1; var f: Int.Type; var tail: Int8 = 2; init(f: Int.Type) { self.f = f } }
public final class C11 { var lead: Int8 = 1; var f: Any.Type; var tail: Int8 = 2; init(f: Any.Type) { self.f = f } }
public final class C12 { var lead: Int8 = 1; var f: K.Type; var tail: Int8 = 2; init(f: K.Type) { self.f = f } }
public final class C13 { var lead: Int8 = 1; var f: (any P).Type; var tail: Int8 = 2; init(f: (any P).Type) { self.f = f } }
public final class C14 { var lead: Int8 = 1; var f: (Int8, Int64, Int8); var tail: Int8 = 2; init(f: (Int8, Int64, Int8)) { self.f = f } }
public final class C15 { var lead: Int8 = 1; var f: [Int]; var tail: Int8 = 2; init(f: [Int]) { self.f = f } }
public final class C16 { var lead: Int8 = 1; var f: [Int: Int]; var tail: Int8 = 2; init(f: [Int: Int]) { self.f = f } }
public final class C17 { var lead: Int8 = 1; var f: String?; var tail: Int8 = 2; init(f: String?) { self.f = f } }
public final class C18 { var lead: Int8 = 1; var f: Character; var tail: Int8 = 2; init(f: Character) { self.f = f } }
public final class C19 { var lead: Int8 = 1; var f: Substring; var tail: Int8 = 2; init(f: Substring) { self.f = f } }
public final class C20 { var lead: Int8 = 1; var f: Range<Int>; var tail: Int8 = 2; init(f: Range<Int>) { self.f = f } }
public final class C21 { var lead: Int8 = 1; var f: ClosedRange<Int8>; var tail: Int8 = 2; init(f: ClosedRange<Int8>) { self.f = f } }
public final class C22 { var lead: Int8 = 1; var f: Int128; var tail: Int8 = 2; init(f: Int128) { self.f = f } }
public final class C23 { var lead: Int8 = 1; var f: UInt8?; var tail: Int8 = 2; init(f: UInt8?) { self.f = f } }
public final class C24 { var lead: Int8 = 1; var f: Float16; var tail: Int8 = 2; init(f: Float16) { self.f = f } }
public final class C25 { var lead: Int8 = 1; var f: SIMD4<Float>; var tail: Int8 = 2; init(f: SIMD4<Float>) { self.f = f } }
public final class C26 { var lead: Int8 = 1; var f: Unmanaged<K>; var tail: Int8 = 2; init(f: Unmanaged<K>) { self.f = f } }
public final class C27 { var lead: Int8 = 1; var f: UnsafePointer<Int>?; var tail: Int8 = 2; init(f: UnsafePointer<Int>?) { self.f = f } }
public final class C28 { var lead: Int8 = 1; var f: AnyObject; var tail: Int8 = 2; init(f: AnyObject) { self.f = f } }
public final class C29 { var lead: Int8 = 1; var f: AnyObject?; var tail: Int8 = 2; init(f: AnyObject?) { self.f = f } }
public final class C30 { var lead: Int8 = 1; var f: any CP; var tail: Int8 = 2; init(f: any CP) { self.f = f } }
public final class C31 { var lead: Int8 = 1; var f: (any CP)?; var tail: Int8 = 2; init(f: (any CP)?) { self.f = f } }
public final class C32 { var lead: Int8 = 1; var f: Any; var tail: Int8 = 2; init(f: Any) { self.f = f } }
public final class C33 { var lead: Int8 = 1; var f: any Error; var tail: Int8 = 2; init(f: any Error) { self.f = f } }
public final class C34 { var lead: Int8 = 1; var f: any P & Q; var tail: Int8 = 2; init(f: any P & Q) { self.f = f } }
public final class C35 { var lead: Int8 = 1; var f: KeyPath<K, Int>; var tail: Int8 = 2; init(f: KeyPath<K, Int>) { self.f = f } }
public final class C36 { var lead: Int8 = 1; var f: @convention(c) () -> Void; var tail: Int8 = 2; init(f: @convention(c) () -> Void) { self.f = f } }
public final class C37 { var lead: Int8 = 1; var f: ObjectIdentifier; var tail: Int8 = 2; init(f: ObjectIdentifier) { self.f = f } }
public final class C38 { var lead: Int8 = 1; var f: Dir??; var tail: Int8 = 2; init(f: Dir??) { self.f = f } }
public final class C39 { var lead: Int8 = 1; var f: Result<Int8, Never>; var tail: Int8 = 2; init(f: Result<Int8, Never>) { self.f = f } }
public final class C40 { var lead: Int8 = 1; var f: Duration; var tail: Int8 = 2; init(f: Duration) { self.f = f } }
public final class C41 { var lead: Int8 = 1; var f: StaticString; var tail: Int8 = 2; init(f: StaticString) { self.f = f } }
public final class C42 { var lead: Int8 = 1; var f: ArraySlice<Int>; var tail: Int8 = 2; init(f: ArraySlice<Int>) { self.f = f } }
public final class C43 { var lead: Int8 = 1; var f: Empty; var tail: Int8 = 2; init(f: Empty) { self.f = f } }
public final class C44 { var lead: Int8 = 1; var f: (); var tail: Int8 = 2; init(f: ()) { self.f = f } }
public final class C45 { var lead: Int8 = 1; var f: Never?; var tail: Int8 = 2; init(f: Never?) { self.f = f } }
public final class C46 { var lead: Int8 = 1; var f: SP; var tail: Int8 = 2; init(f: SP) { self.f = f } }
public final class C47 { var lead: Int8 = 1; var f: SP?; var tail: Int8 = 2; init(f: SP?) { self.f = f } }
public final class C48 { var lead: Int8 = 1; var f: RefSP; var tail: Int8 = 2; init(f: RefSP) { self.f = f } }
public final class C49 { var lead: Int8 = 1; var f: RefSP?; var tail: Int8 = 2; init(f: RefSP?) { self.f = f } }
public final class C50 { var lead: Int8 = 1; var f: RefSP??; var tail: Int8 = 2; init(f: RefSP??) { self.f = f } }
public final class C51 { var lead: Int8 = 1; var f: One; var tail: Int8 = 2; init(f: One) { self.f = f } }
public final class C52 { var lead: Int8 = 1; var f: Big300; var tail: Int8 = 2; init(f: Big300) { self.f = f } }
public final class C53 { var lead: Int8 = 1; var f: Big300?; var tail: Int8 = 2; init(f: Big300?) { self.f = f } }
public final class C54 { var lead: Int8 = 1; var f: Inner; var tail: Int8 = 2; init(f: Inner) { self.f = f } }
public final class C55 { var lead: Int8 = 1; var f: (Inner, Int8); var tail: Int8 = 2; init(f: (Inner, Int8)) { self.f = f } }
public final class C56 { var lead: Int8 = 1; var f: Pair<Int8>; var tail: Int8 = 2; init(f: Pair<Int8>) { self.f = f } }
public final class C57 { var lead: Int8 = 1; var f: Pair<Inner>; var tail: Int8 = 2; init(f: Pair<Inner>) { self.f = f } }
public final class C58 { var lead: Int8 = 1; var f: K?; var tail: Int8 = 2; init(f: K?) { self.f = f } }
public final class C59 { var lead: Int8 = 1; var f: [K?]; var tail: Int8 = 2; init(f: [K?]) { self.f = f } }
public final class C60 { var lead: Int8 = 1; var f: Set<Int>?; var tail: Int8 = 2; init(f: Set<Int>?) { self.f = f } }
public final class C61 { var lead: Int8 = 1; var f: UnsafeRawBufferPointer; var tail: Int8 = 2; init(f: UnsafeRawBufferPointer) { self.f = f } }
public final class C62 { var lead: Int8 = 1; var f: Int8?; var tail: Int8 = 2; init(f: Int8?) { self.f = f } }
public final class C63 { var lead: Int8 = 1; var f: Double?; var tail: Int8 = 2; init(f: Double?) { self.f = f } }
public final class C64 { var lead: Int8 = 1; var f: Float?; var tail: Int8 = 2; init(f: Float?) { self.f = f } }
public final class C65 { var lead: Int8 = 1; var f: Optional<Optional<Int>>; var tail: Int8 = 2; init(f: Optional<Optional<Int>>) { self.f = f } }
public final class C66 { var lead: Int8 = 1; var f: CollectionOfOne<Int8>; var tail: Int8 = 2; init(f: CollectionOfOne<Int8>) { self.f = f } }
public final class C67 { var lead: Int8 = 1; var f: Wrapper; var tail: Int8 = 2; init(f: Wrapper) { self.f = f } }
public final class C68 { var lead: Int8 = 1; var f: Wrapper?; var tail: Int8 = 2; init(f: Wrapper?) { self.f = f } }
public final class C69 { var lead: Int8 = 1; var f: Mixed; var tail: Int8 = 2; init(f: Mixed) { self.f = f } }
public final class C70 { var lead: Int8 = 1; var f: Mixed?; var tail: Int8 = 2; init(f: Mixed?) { self.f = f } }
public final class C71 { var lead: Int8 = 1; var f: Fn2; var tail: Int8 = 2; init(f: Fn2) { self.f = f } }
public final class C72 { var lead: Int8 = 1; var f: Fn2?; var tail: Int8 = 2; init(f: Fn2?) { self.f = f } }
public final class C73 { var lead: Int8 = 1; var f: WeakBox; var tail: Int8 = 2; init(f: WeakBox) { self.f = f } }
public final class C74 { var lead: Int8 = 1; var f: UnownedBox; var tail: Int8 = 2; init(f: UnownedBox) { self.f = f } }
public final class C75 { var lead: Int8 = 1; var f: UnownedBox?; var tail: Int8 = 2; init(f: UnownedBox?) { self.f = f } }
public final class C76 { var lead: Int8 = 1; var f: Str2?; var tail: Int8 = 2; init(f: Str2?) { self.f = f } }
public final class C77 { var lead: Int8 = 1; var f: Str2??; var tail: Int8 = 2; init(f: Str2??) { self.f = f } }
