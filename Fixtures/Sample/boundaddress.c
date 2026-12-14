// The address of an imported symbol, as a value.
//
// A reference to an imported symbol loads its address from a slot the
// loader binds (`adrp; ldr x0, [got]`). The symbol's bare name means the
// variable's value in C, so the address is `&extValue`.
//
//   return_address  `ldr x0, [got]; ret`: returns &extValue.
//   return_value    `ldr x8, [got]; ldr w0, [x8]; ret`: returns extValue.
//   store_address   stores &extValue through its argument.
//   pass_address    take(&extValue).
//   pass_function   takeFn(extFunc): a function's name is its address,
//                   and `&extFunc` says the same.
//   test_address    `cbz` on the address: `&extValue == 0`, spelled once.
extern int extValue __attribute__((weak_import));
extern void take(const int *p);
extern int extFunc(int);
extern void takeFn(int (*f)(int));

const int *return_address(void) { return &extValue; }
int return_value(void) { return extValue; }
void store_address(const int **out) { *out = &extValue; }
void pass_address(void) { take(&extValue); }
void pass_function(void) { takeFn(extFunc); }
int test_address(void) { return &extValue ? 7 : 9; }
