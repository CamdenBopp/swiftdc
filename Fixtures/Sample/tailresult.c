// A C function that ends each path in a tail call, with no signature in
// the image. `pick` returns what `tr_ext` returns on every path (`b
// _tr_ext` at -O2), so an exit there is not a return of nothing.
// `relay` forwards one call. `note` calls and then returns its own
// constant: its `ret` is an ordinary one. `drop` ends one path in a tail
// call of `free`, which its header declares to return nothing. `length`
// ends one in a tail call of `strlen`, whose header declares a result.
#include <stdlib.h>
#include <string.h>

extern int tr_ext(int);

int tr_pick(int x) {
    switch (x) {
    case 1: case 3: case 5: case 8: case 13: return tr_ext(9);
    case 2: case 4: return tr_ext(8);
    default: return tr_ext(0);
    }
}

int tr_relay(int x) {
    if (x > 4) return tr_ext(x + 1);
    return tr_ext(x - 1);
}

int tr_note(int x) {
    tr_ext(x);
    return 7;
}

void tr_drop(void *p, int x) {
    if (x > 2) { free(p); return; }
    tr_ext(x);
}

unsigned long tr_length(const char *p, int x) {
    if (x > 2) return strlen(p);
    return (unsigned long)tr_ext(x) * 3;
}
