// See strxrefs.c. Constant string objects built on C strings.
// objectFormed() returns @"audit unique"; objectPassed() passes it to
// CFShow. gObject is a data slot holding the object's address, not the
// string's, and loadsObject() loads it: neither is listed.
#include <CoreFoundation/CoreFoundation.h>
__attribute__((noinline)) CFStringRef objectFormed(void) { return CFSTR("audit unique"); }
__attribute__((noinline)) void objectPassed(void) { CFShow(CFSTR("audit unique")); }
__attribute__((noinline)) void otherObject(void) { CFShow(CFSTR("audit unique!")); }
CFStringRef gObject = CFSTR("audit unique");
__attribute__((noinline)) CFStringRef loadsObject(void) { return gObject; }
