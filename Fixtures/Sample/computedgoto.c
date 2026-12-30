// A computed goto (`goto *table[op]`, labels as values) at -O0: every
// handler and the one exit are reached only through `br x8`, whose
// targets are a static table of label addresses no jump-table rule
// recovers. No edge enters the exit block (`ldr w0, [sp, #…]; ret`) or
// the trap (`brk #0x1`).
// True behaviour: run the byte codes from `total = 3`; 0 adds 5, 1
// triples, 2 stops and returns the total, 3 traps.
int cgRun(const unsigned char *ops) {
    static void *table[] = { &&add, &&triple, &&stop, &&bad };
    int total = 3;
    goto *table[*ops++];
add:
    total += 5;
    goto *table[*ops++];
triple:
    total *= 3;
    goto *table[*ops++];
stop:
    return total;
bad:
    __builtin_trap();
}

// A tail call through a pointer is an indirect jump with no proven target
// too, and this function's early return is reached by a branch
// (`tbnz w1, #31, <ret>`): it prints inside the `if`, once. Built -O1.
// True behaviour: calls f(x) unless x is negative.
void cgTail(void (*f)(int), int x) {
    if (x < 0) return;
    f(x);
}

// The same early return beside a tail call through a table of pointers,
// a jump whose target is not proven (`ldr x1, [x8, x9, lsl #3]; br x1`).
// The return is reached by its branch and prints once, inside the `if`.
// True behaviour: calls cgHooks[x & 3](x) unless x is negative.
void (*cgHooks[4])(int);
void cgHook(int x) {
    if (x < 0) return;
    cgHooks[x & 3](x);
}
