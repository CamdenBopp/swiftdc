// A switch on a 32-bit subject. clang bounds the subject with a 32-bit
// compare and then copies it into the 64-bit index the table load reads:
//
//     cmp w0, #9 ; b.hi default ; mov w8, w0 ; ... ; ldrb w11, [x9, x8]
//
// `mov w8, w0` zero-extends, so x8 is the w0 the guard bounded: ten
// entries. arm64e clamps the copy instead (`mov w8, w0; cmp x8, #9;
// csel x8, x8, xzr, ls`).

__attribute__((noinline)) long wsink(long a, long b) { return a * 31 + b; }

// case k: wsink(y + k, k), default -1; then r + wsink(r, y).
long pickWord(int x, long y) {
    long r;
    switch (x) {
    case 0: r = wsink(y, 0); break;
    case 1: r = wsink(y + 1, 1); break;
    case 2: r = wsink(y + 2, 2); break;
    case 3: r = wsink(y + 3, 3); break;
    case 4: r = wsink(y + 4, 4); break;
    case 5: r = wsink(y + 5, 5); break;
    case 6: r = wsink(y + 6, 6); break;
    case 7: r = wsink(y + 7, 7); break;
    case 8: r = wsink(y + 8, 8); break;
    case 9: r = wsink(y + 9, 9); break;
    default: r = -1; break;
    }
    return r + wsink(r, y);
}

// The same over an unsigned char: the subject is masked, not copied.
long pickChar(unsigned char x, long y) {
    long r;
    switch (x) {
    case 0: r = wsink(y, 10); break;
    case 1: r = wsink(y + 1, 11); break;
    case 2: r = wsink(y + 2, 12); break;
    case 3: r = wsink(y + 3, 13); break;
    case 4: r = wsink(y + 4, 14); break;
    case 5: r = wsink(y + 5, 15); break;
    case 6: r = wsink(y + 6, 16); break;
    case 7: r = wsink(y + 7, 17); break;
    case 8: r = wsink(y + 8, 18); break;
    case 9: r = wsink(y + 9, 19); break;
    default: r = -3; break;
    }
    return r + wsink(r, y);
}
