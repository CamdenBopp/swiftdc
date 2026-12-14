// A C function the SDK declares never to return (`abort`, `exit`: `__dead2`
// in stdlib.h). clang -O2 puts no trap after the call, so the block laid out
// next belongs to another branch:
//
//   noreturn_direct:  cmp w0, #4; b.eq cold; cmp w0, #3; b.ne tail;
//                     bl _abort            <- nothing follows this
//               cold: bl _noreturn_direct.cold.1   (exit(2), outlined)
//
// True behaviour: x == 3 aborts, x == 4 exits with 2, anything else returns
// noreturn_g(x). Neither aborting path runs the other's call.
//
// noreturn_cold: both arms print and abort, and clang outlines each into a
// `.cold` function that itself never returns:
//
//   bl _noreturn_cold.cold.2   <- puts("neg"); abort()
//   bl _noreturn_cold.cold.1   <- puts("seven"); abort()
//
// True behaviour: x < 0 prints "neg" and aborts, x == 7 prints "seven" and
// aborts, anything else returns noreturn_g(x) + 1.
//
// noreturn_three: the third call is not outlined, so an import is followed
// by another arm's block:
//
//   bl __exit                   <- nothing follows this
//   bl _noreturn_three.cold.1   <- exit(2), reached only from x == 4
//   bl _abort                   <- reached only from x == 3
//
// True behaviour: 3 aborts, 4 exits with 2, 5 exits at once with 3.
//
// libCNoReturnShadow links the same object against cnoreturnkit.c, whose
// `abort`, `exit` and `_exit` return: there the call keeps its fall-through edge.
#include <stdlib.h>
#include <stdio.h>
#include <unistd.h>

extern int noreturn_g(int);

int noreturn_direct(int x) {
    if (x == 3) abort();
    if (x == 4) exit(2);
    return noreturn_g(x);
}

int noreturn_cold(int x) {
    if (x < 0) { puts("neg"); abort(); }
    if (x == 7) { puts("seven"); abort(); }
    return noreturn_g(x) + 1;
}

int noreturn_three(int x) {
    if (x == 3) abort();
    if (x == 4) exit(2);
    if (x == 5) _exit(3);
    return noreturn_g(x);
}
