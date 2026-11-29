#import <Foundation/Foundation.h>
// On arm64e each call below goes through an authenticated import stub,
//   adrp x17, slot@PAGE; add x17, x17, slot@PAGEOFF; ldr x16, [x17]; braa x16, x17
// and the slot it loads is bound signed with key IA and its own address.
//
// True behaviour: auth_stub_kept(x) is objc_retain(x), which returns x;
// auth_stub_measured(s) is strlen(s) + 3.
//
// A test rewrites each stub's branch to brab in a copy. That copy's stubs
// authenticate with the wrong key, so a call through one faults before it
// reaches objc_retain.
extern id objc_retain(id);
id auth_stub_kept(id x) { return objc_retain(x); }
unsigned long auth_stub_measured(const char *s) { return strlen(s) + 3; }
