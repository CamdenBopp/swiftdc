// The true behaviour of each function, for the tests that read the
// renders of libCxxLifeUse:
//   Made::Made(long)            stores x into this->n (trivial lifetime)
//   Tiny::Tiny(int)             stores x into a four-byte this->n
//   refill(Made *)              adds 5 to m->n: an ordinary callee given the address
//   makePair(long)              returns {x, x + 1} in x0 and x1
//   Owned::Owned(long)          stores x, logs 0
//   Owned::Owned(const Owned&)  copies n, logs 1; the source stays live
//   Owned::Owned(Owned&&)       copies n, writes -1 to the source, logs 3
//   Owned::~Owned()             logs 2; takes only `this`
//   makeOwned(long)             constructs into the caller's x8 storage
//   useOwned(Owned)             takes the address of the caller's copy
//   Both::second                reached from a BaseB* through a thunk
//                               that subtracts 16 from `this`
#include "cxxlife.h"
#define NI __attribute__((noinline))
// The log is a store the optimizer cannot drop. With an empty body clang
// proved the function had no effect and deleted every call of it, so
// the constructors and the destructor logged nothing.
volatile long cxxLogged;
NI void cxxLog(long value) { cxxLogged = value; }
NI Made::Made(long x) : n(x) {}
NI Tiny::Tiny(int x) : n(x) {}
NI void refill(Made *m) { m->n += 5; }
NI Pair2 makePair(long x) { return {x, x + 1}; }
NI Owned::Owned(long x) : n(x) { cxxLog(0); }
NI Owned::Owned(const Owned &other) : n(other.n) { cxxLog(1); }
NI Owned::Owned(Owned &&other) : n(other.n) { other.n = -1; cxxLog(3); }
NI Owned::~Owned() { cxxLog(2); }
NI Owned makeOwned(long x) { return Owned(x); }
NI long useOwned(Owned o) { return o.n; }
NI long BaseA::first() const { return a; }
BaseA::~BaseA() {}
NI long BaseB::second() const { return b; }
BaseB::~BaseB() {}
NI long Both::second() const { return c; }
Both::Both(long x) { a = x; b = x + 1; c = x + 2; }
NI long callSecond(const BaseB *b) { return b->second(); }
// Not a tail call: `blr` through the same vtable word.
NI long callSecondPlus(const BaseB *b) { return b->second() + 1; }
// The deleting destructor, two words after `second`.
NI void destroyB(BaseB *b) { delete b; }
// The same two loads and a jump, through a table that is no vtable: the
// image has no `vtable for Table`.
NI long callTable(const Table *t) { return t->fns[0](t); }
// And through a pointer to something that is no class.
NI long callSlot(const long *const *words) { return ((long (*)(const long *const *))words[0][0])(words); }
