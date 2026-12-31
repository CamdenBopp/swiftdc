// Unoptimized C keeps every variable in the frame, so a loop carries
// its counter and its accumulator there and in no register.
//
// lf_fold: `acc` and `i` are frame words, each loaded, changed and
// stored back in the body (`ldr w8, [sp, #0x10]; add w8, w8, #1; str w8,
// [sp, #0x10]`). The switch keeps the loop from being read as a counted
// one, and the scrutinee's copy is a third frame word, stored before it
// is loaded on every pass: not carried.
//
// lf_pass: the same loop with the accumulator's address handed to a
// call, so the stores to it start at a passed address.
extern int lf_ext(int);
extern void lf_take(int *);

int lf_fold(const int *v, int n) {
    int acc = 0;
    for (int i = 0; i < n; i++) {
        switch (v[i]) {
        case 0: acc += 1; break;
        case 1: continue;
        case 3: acc <<= 1; break;
        case 4: acc -= 3; break;
        default: acc = lf_ext(acc); break;
        }
        acc ^= i;
    }
    return acc;
}

int lf_pass(const int *v, int n) {
    int acc = 0;
    for (int i = 0; i < n; i++) {
        switch (v[i]) {
        case 0: acc += 1; break;
        case 1: continue;
        default: lf_take(&acc); break;
        }
        acc ^= i;
    }
    return acc;
}
