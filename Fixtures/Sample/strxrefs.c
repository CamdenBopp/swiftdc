// Sprint 217 (X03): who refers to a string literal, and how.
// -O1. True behaviour: "audit unique" is one string in __cstring.
// passes() hands its address to puts. forms() returns its address
// without a call. gPointer is a data slot holding its address, and
// loadsPointer() loads that slot. twoUses() copies its bytes (the first
// load is at its first byte) and passes it to puts.
// "audit unique!" and "an audit unique" are different strings that
// contain the text. strxrefsraw.s adds a second "audit unique" at its own
// address and the address of "unique" inside it. The bytes "audit unique"
// in __const with no terminator are no string.
#include <stdio.h>
#include <string.h>
const char *gPointer = "audit unique";
__attribute__((noinline)) int passes(void) { return puts("audit unique"); }
__attribute__((noinline)) const char *forms(void) { return "audit unique"; }
__attribute__((noinline)) const char *loadsPointer(void) { return gPointer; }
__attribute__((noinline)) int twoUses(char *out) { strcpy(out, "audit unique"); return puts("audit unique"); }
__attribute__((noinline)) int longer(void) { return puts("audit unique!"); }
__attribute__((noinline)) int prefixed(void) { return puts("an audit unique"); }
// A call that returns here, where the others tail-call.
__attribute__((noinline)) int callsThenAdds(void) { return puts("audit unique") + 1; }
// A store to the slot and the slot's own address: neither loads it.
__attribute__((noinline)) void setsPointer(const char *p) { gPointer = p; }
__attribute__((noinline)) const char **addressOfPointer(void) { return &gPointer; }
// A slot holding another string's address.
const char *gOther = "audit unique!";
__attribute__((noinline)) const char *loadsOther(void) { return gOther; }
// More strings that contain "unique" than a failed match lists.
__attribute__((noinline)) const char *more(int i) { return i == 0 ? "unique a" : i == 1 ? "unique b" : "unique c"; }
const char gRawBytes[12] = { 'a','u','d','i','t',' ','u','n','i','q','u','e' };
__attribute__((noinline)) char rawByte(int i) { return gRawBytes[i]; }
