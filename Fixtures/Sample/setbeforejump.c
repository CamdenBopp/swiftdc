// A threaded interpreter: each handler ends in a computed goto, `br`
// through a register whose targets are a table of label addresses no
// jump-table rule recovers. What a handler does is all in the registers
// it sets before that jump.
//
// sbj_run at -O2: the accumulator is w0, the cursor x19, the table x20.
// `inc` is `add w0, w0, #1`, then the dispatch `ldrb w8, [x19], #1; ldr
// x8, [x20, x8, lsl #3]; br x8` steps the cursor. `call` is `bl sbj_ext`
// (acc is already in w0 and stays there) and the same dispatch: x0 is
// the call's, which has its own statement, and only x19 is set after it.
// True behaviour: run the byte codes from acc = 1; 0 returns acc, 1 adds
// one, 2 replaces acc with sbj_ext(acc).
extern int sbj_ext(int);

int sbj_run(const unsigned char *code) {
    static void *labels[] = { &&halt, &&inc, &&call };
    int acc = 1;
    goto *labels[*code++];
inc:
    acc += 1;
    goto *labels[*code++];
call:
    acc = sbj_ext(acc);
    goto *labels[*code++];
halt:
    return acc;
}
