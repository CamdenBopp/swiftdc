// An import whose name starts with two underscores is reserved to the
// implementation, and nothing in the name bounds its parameters. These
// three have no declaration in any table swiftdc holds.
//
// hook_after: calls g(a), then __ri_hook() with no argument, then
// __ri_hook2(a). x0 at the second call still holds g's result, which is
// not an argument of __ri_hook.
//
// hook_keep: __ri_enter() takes nothing; x0 and x1 still hold the
// function's own parameters. Returns a + b.
extern long ri_g(long);
extern void __ri_hook(void);
extern void __ri_hook2(long);
extern void __ri_enter(void);

void ri_hook_after(long a) {
    ri_g(a);
    __ri_hook();
    __ri_hook2(a);
}

long ri_hook_keep(long a, long b) {
    __ri_enter();
    return a + b;
}
