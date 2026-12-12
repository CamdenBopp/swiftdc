// Defined global variables, referenced by address (sprint 215, X01):
//
//   adrp x8, _gCounter@PAGE ; str x0, [x8, _gCounter@PAGEOFF]
//
// The symbol names the storage, not what it holds: gCounter starts at 7
// and holds whatever was last stored.
//
// True behaviour: writeCounter stores its argument to gCounter.
// addressOfCounter returns &gCounter. bumpPrivate increments the static
// gPrivate. writeZero stores to the zero-initialised gZero (__common).
// writeSecond stores to gPair[1], eight bytes into gPair, which has no
// symbol of its own. writeIndexed stores to gPair[i]. readCounter
// returns the current gCounter.
// writeConstant cannot exist: kLimit is const and lives in __TEXT.
long gCounter = 7;
long gZero;
static long gPrivate = 3;
long gPair[2] = {1, 2};
const long kLimit = 99;

__attribute__((noinline)) void writeCounter(long v) { gCounter = v; }
__attribute__((noinline)) long *addressOfCounter(void) { return &gCounter; }
__attribute__((noinline)) void bumpPrivate(void) { gPrivate++; }
__attribute__((noinline)) void writeZero(long v) { gZero = v; }
__attribute__((noinline)) void writeSecond(long v) { gPair[1] = v; }
__attribute__((noinline)) void writeIndexed(long i, long v) { gPair[i] = v; }
__attribute__((noinline)) long readCounter(void) { return gCounter; }
__attribute__((noinline)) const long *addressOfLimit(void) { return &kLimit; }
