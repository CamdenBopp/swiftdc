// Another library's `_NSConcreteGlobalBlock`: a symbol of the block class's
// name that is not libSystem's, and something to hand a pointer to.
void *_NSConcreteGlobalBlock[32];
void fake_take(const void *p) { (void)p; }
