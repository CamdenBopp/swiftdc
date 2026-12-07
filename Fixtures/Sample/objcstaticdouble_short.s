// Only the class bind is in __objc_doubleobj. The next section's first word
// resembles a Double payload, but it is outside this record.
.section __DATA_CONST,__objc_doubleobj
.p2align 3
.globl _dlShortRecord
_dlShortRecord:
.quad _OBJC_CLASS_$_NSConstantDoubleNumber

.section __DATA_CONST,__const
.quad 0x400c000000000000
