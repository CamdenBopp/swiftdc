// A weak import is tested by its address, which is null when the symbol
// was not found at load.
//
//   weak_read    `ldr x8, [got]; cbz x8`: tests &weakValue, then reads
//                weakValue. True: &weakValue ? weakValue : -1.
//   weak_call    the same test of a weak function, then a tail call of it.
//   strong_zero  reads a variable of this image and tests its value:
//                true `strongValue == 0`.
//   call_store   `bl weakFunction; str; ret`: void, and no return writes x0,
//                so x0 is the call's leftover: `x0 = ?`, never a value.
//   pointer_zero tests a pointer variable that starts as &weakValue and
//                that the program can rewrite: true `valuePointer == 0`,
//                not a test of the symbol's address.
extern int weakValue __attribute__((weak_import));
extern int weakFunction(int) __attribute__((weak_import));
int strongValue = 3;
int *valuePointer = &weakValue;

int weak_read(void) { return &weakValue ? weakValue : -1; }
int weak_call(int x) { return weakFunction ? weakFunction(x) : -1; }
__attribute__((noinline)) int strong_zero(void) { return strongValue == 0 ? 7 : 9; }
__attribute__((noinline)) int pointer_zero(void) { return valuePointer == 0 ? 7 : 9; }
int stored;
void call_store(int x) { weakFunction(x); stored = x; }
