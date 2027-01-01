
import Foundation
public enum Dir { case n, e, s, w }
public enum One { case only }
public enum Big { case c0, c1, c2, c3, c4, c5, c6, c7, c8, c9, c10, c11, c12, c13, c14, c15, c16, c17, c18, c19, c20, c21, c22, c23, c24, c25, c26, c27, c28, c29, c30, c31, c32, c33, c34, c35, c36, c37, c38, c39, c40, c41, c42, c43, c44, c45, c46, c47, c48, c49, c50, c51, c52, c53, c54, c55, c56, c57, c58, c59, c60, c61, c62, c63, c64, c65, c66, c67, c68, c69, c70, c71, c72, c73, c74, c75, c76, c77, c78, c79, c80, c81, c82, c83, c84, c85, c86, c87, c88, c89, c90, c91, c92, c93, c94, c95, c96, c97, c98, c99, c100, c101, c102, c103, c104, c105, c106, c107, c108, c109, c110, c111, c112, c113, c114, c115, c116, c117, c118, c119, c120, c121, c122, c123, c124, c125, c126, c127, c128, c129, c130, c131, c132, c133, c134, c135, c136, c137, c138, c139, c140, c141, c142, c143, c144, c145, c146, c147, c148, c149, c150, c151, c152, c153, c154, c155, c156, c157, c158, c159, c160, c161, c162, c163, c164, c165, c166, c167, c168, c169, c170, c171, c172, c173, c174, c175, c176, c177, c178, c179, c180, c181, c182, c183, c184, c185, c186, c187, c188, c189, c190, c191, c192, c193, c194, c195, c196, c197, c198, c199, c200, c201, c202, c203, c204, c205, c206, c207, c208, c209, c210, c211, c212, c213, c214, c215, c216, c217, c218, c219, c220, c221, c222, c223, c224, c225, c226, c227, c228, c229, c230, c231, c232, c233, c234, c235, c236, c237, c238, c239, c240, c241, c242, c243, c244, c245, c246, c247, c248, c249, c250, c251, c252, c253, c254, c255, c256, c257, c258, c259, c260, c261, c262, c263, c264, c265, c266, c267, c268, c269, c270, c271, c272, c273, c274, c275, c276, c277, c278, c279, c280, c281, c282, c283, c284, c285, c286, c287, c288, c289, c290, c291, c292, c293, c294, c295, c296, c297, c298, c299 }
@inline(never) public func sinkInt(_ x: Int) { print(x) }

// Argument numbering beside an enum formal.
@inline(never) public func mixA(_ s: String, _ d: Dir) -> Bool { d == .s }          // d in w2
@inline(never) public func mixB(_ a: Int?, _ d: Dir) -> Bool { a == nil }           // tag of a in w1
@inline(never) public func mixC(_ p: (Int, Int), _ d: Dir) -> Bool { p.1 == 2 }     // p.1 in x1
@inline(never) public func mixD(_ one: One, _ d: Dir, _ n: Int) -> Bool { n == 1 }  // d in w0, n in x1
@inline(never) public func mixE(_ f: Double, _ d: Dir, _ n: Int) -> Bool { n == 1 } // f in d0, d in w0, n in x1
@inline(never) public func mixF(_ f: Double, _ n: Int, _ d: Dir) -> Bool { n == 1 } // n in x0, d in w1
@inline(never) public func mixG(_ d: Dir?, _ n: Int) -> Bool { n == 3 }             // Optional<Dir> in w0

// 300 cases: the tag is 16 bits (GenEnum.cpp NoPayload: ceil(log2(n)) bits rounded to a byte).
@inline(never) public func bigIs257(_ b: Big) -> Bool { b == .c257 }
@inline(never) public func bigMake258() -> Big { .c258 }
@inline(never) public func bigIs1(_ b: Big) -> Bool { b == .c1 }

// A jump-table switch over a no-payload enum.
public enum Op { case a, b, c, d, e, f, g, h }
@inline(never) public func run(_ o: Op) {
    switch o {
    case .a: sinkInt(100)
    case .b: sinkInt(2000)
    case .c: sinkInt(31)
    case .d: sinkInt(47)
    case .e: sinkInt(5)
    case .f: sinkInt(66)
    case .g: sinkInt(7777)
    case .h: sinkInt(8)
    }
}

// indirect enum: payload is the box, tag in the box pointer's spare bits.
public indirect enum Tree { case leaf(Int), node(Tree, Tree), empty, hole }
@inline(never) public func treeEmpty() -> Tree { .empty }
@inline(never) public func treeHole() -> Tree { .hole }
@inline(never) public func isLeaf(_ t: Tree) -> Bool { if case .leaf = t { return true }; return false }
@inline(never) public func isNode(_ t: Tree) -> Bool { if case .node = t { return true }; return false }
@inline(never) public func isHole(_ t: Tree) -> Bool { if case .hole = t { return true }; return false }

// Address-only payload (resilient Foundation.URL): tag through value witnesses.
public enum Res { case url(URL), none, other }
@inline(never) public func resIsOther(_ r: Res) -> Bool { if case .other = r { return true }; return false }
@inline(never) public func resMakeOther() -> Res { .other }
@inline(never) public func urlIsNil(_ u: URL?) -> Bool { u == nil }
@inline(never) public func urlNil() -> URL? { nil }

// Generic multi-payload: swift_getEnumCaseMultiPayload / swift_storeEnumTagMultiPayload.
public enum Either<L, R> { case left(L), right(R), neither, both }
@inline(never) public func isRight<L, R>(_ e: Either<L, R>) -> Bool { if case .right = e { return true }; return false }
@inline(never) public func isBoth<L, R>(_ e: Either<L, R>) -> Bool { if case .both = e { return true }; return false }
@inline(never) public func makeBoth<L, R>(_: L.Type, _: R.Type) -> Either<L, R> { .both }
@inline(never) public func makeRight<L, R>(_ r: R, _: L.Type) -> Either<L, R> { .right(r) }
// Generic single-payload.
public enum Maybe<T> { case just(T), nothing, unknown }
@inline(never) public func isUnknown<T>(_ m: Maybe<T>) -> Bool { if case .unknown = m { return true }; return false }
@inline(never) public func makeUnknown<T>(_: T.Type) -> Maybe<T> { .unknown }
@inline(never) public func optIsNil<T>(_ m: T?) -> Bool { m == nil }

// Optional scalar chosen at run time.
@inline(never) public func sinkOpt(_ x: Int?) { print(x as Any) }
@inline(never) public func callOpt(_ c: Bool) { sinkOpt(c ? nil : 5) }
@inline(never) public func callOptPass(_ x: Int?) { sinkOpt(x) }
@inline(never) public func retOpt(_ c: Bool) -> Int? { c ? nil : 5 }
@inline(never) public func optInt32Nil() -> Int32? { nil }
@inline(never) public func optInt32Seven() -> Int32? { 7 }
@inline(never) public func optStr() -> String? { nil }
@inline(never) public func optStrIsNil(_ s: String?) -> Bool { s == nil }
@inline(never) public func optArrIsNil(_ s: [Int]?) -> Bool { s == nil }
@inline(never) public func optFnIsNil(_ f: (() -> Void)?) -> Bool { f == nil }
