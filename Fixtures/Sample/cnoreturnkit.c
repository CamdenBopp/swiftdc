// A library that exports `abort`, `exit` and `_exit` and returns from each: the
// spelling alone promises nothing (see cnoreturn.c).
void abort(void) {}
void exit(int code) { (void)code; }
void _exit(int code) { (void)code; }
int noreturn_g(int x) { return x; }
