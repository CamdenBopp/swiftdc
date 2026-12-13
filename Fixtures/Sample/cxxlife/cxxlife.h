// C++ types with nontrivial lifetimes, imported into Swift (sprints 233
// to 238). See cxxlife.cpp for what each function does.
#pragma once
void cxxLog(long);
struct Made { long n; Made(long x); };
struct Tiny { int n; Tiny(int x); };
void refill(Made *m);
struct Pair2 { long a; long b; };
Pair2 makePair(long x);
struct Owned {
    long n;
    Owned(long x);
    Owned(const Owned &other);
    Owned(Owned &&other);
    ~Owned();
};
Owned makeOwned(long x);
long useOwned(Owned o);
struct BaseA { long a; virtual long first() const; virtual ~BaseA(); };
struct BaseB { long b; virtual long second() const; virtual ~BaseB(); };
struct Both : BaseA, BaseB { long c; long second() const override; Both(long x); };
long callSecond(const BaseB *b);
long callSecondPlus(const BaseB *b);
void destroyB(BaseB *b);
struct Table { long (**fns)(const Table *); };
long callTable(const Table *t);
long callSlot(const long *const *words);
