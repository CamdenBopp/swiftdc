// Resilient library: a client cannot know these classes' metadata or instance size.
open class RBase {
    public var a: Int = 1
    public init() {}
    open func f() -> Int { a }
    open func g() -> Int { 2 }
}
open class RGen<T> {
    public var t: T
    public init(_ t: T) { self.t = t }
    open func get() -> T { t }
}
