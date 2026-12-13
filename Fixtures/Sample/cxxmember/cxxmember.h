#pragma once
struct Counter {
    long n;
    long plus(long x) const;
    void bump(long by);
    static long twice(long x);
};
long freeTwice(long x);
