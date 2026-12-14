// Authored typed-throwing bodies for typederrorbuffer.swift, whose types
// these use. Each returns a five-word Big through x8 when k is not 0,
// and otherwise throws Fault.high (tag 2) through the error buffer, in a
// shape that leaves the tag at the return unproven.
.text
.p2align 2

// A leaf the first body calls: it does nothing.
_typed_error_buffer_leaf:
    ret

// Shared: fill the result buffer with five sevens.
.macro FILL
    mov x9, #7
    stp x9, x9, [x8]
    stp x9, x9, [x8, #16]
    str x9, [x8, #32]
.endm

// TypedErrorBuffer.storeThenCall(Swift.Int) throws(TypedErrorBuffer.Fault) -> TypedErrorBuffer.Big
// x0 = k, x1 = the error buffer. A call follows the store.
.globl _$s16TypedErrorBuffer13storeThenCallyAA3BigVSiAA5FaultOYKF
_$s16TypedErrorBuffer13storeThenCallyAA3BigVSiAA5FaultOYKF:
    cbnz x0, 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w9, #2
    strb w9, [x1]
    bl _typed_error_buffer_leaf
    mov w21, #1
    ldp x29, x30, [sp], #16
    ret
1:
    FILL
    ret

// TypedErrorBuffer.storeThenStore(Swift.Int, Swift.UnsafeMutablePointer<Swift.UInt8>) throws(TypedErrorBuffer.Fault) -> TypedErrorBuffer.Big
// x0 = k, x1 = p, x2 = the error buffer. A store through p follows.
.globl _$s16TypedErrorBuffer14storeThenStoreyAA3BigVSi_Spys5UInt8VGtAA5FaultOYKF
_$s16TypedErrorBuffer14storeThenStoreyAA3BigVSi_Spys5UInt8VGtAA5FaultOYKF:
    cbnz x0, 1f
    mov w9, #2
    strb w9, [x2]
    mov w10, #1
    strb w10, [x1]
    mov w21, #1
    ret
1:
    FILL
    ret

// TypedErrorBuffer.wordStore(Swift.Int) throws(TypedErrorBuffer.Fault) -> TypedErrorBuffer.Big
// x0 = k, x1 = the error buffer. The store is a 32-bit word.
.globl _$s16TypedErrorBuffer9wordStoreyAA3BigVSiAA5FaultOYKF
_$s16TypedErrorBuffer9wordStoreyAA3BigVSiAA5FaultOYKF:
    cbnz x0, 1f
    mov w9, #2
    str w9, [x1]
    mov w21, #1
    ret
1:
    FILL
    ret

// TypedErrorBuffer.offsetStore(Swift.Int) throws(TypedErrorBuffer.Fault) -> TypedErrorBuffer.Big
// x0 = k, x1 = the error buffer. The byte is stored at its second byte.
.globl _$s16TypedErrorBuffer11offsetStoreyAA3BigVSiAA5FaultOYKF
_$s16TypedErrorBuffer11offsetStoreyAA3BigVSiAA5FaultOYKF:
    cbnz x0, 1f
    mov w9, #2
    strb w9, [x1, #1]
    mov w21, #1
    ret
1:
    FILL
    ret

// TypedErrorBuffer.indexStore(Swift.Int) throws(TypedErrorBuffer.Fault) -> TypedErrorBuffer.Big
// x0 = k, x1 = the error buffer. The byte is stored at an index register
// from the buffer: where that lands is the register's to say.
.globl _$s16TypedErrorBuffer10indexStoreyAA3BigVSiAA5FaultOYKF
_$s16TypedErrorBuffer10indexStoreyAA3BigVSiAA5FaultOYKF:
    cbnz x0, 1f
    mov w9, #2
    mov x10, #0
    strb w9, [x1, x10]
    mov w21, #1
    ret
1:
    FILL
    ret
.subsections_via_symbols
