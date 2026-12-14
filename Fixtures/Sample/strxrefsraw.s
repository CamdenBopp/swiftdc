// See strxrefs.c. A second string with the same text in its own C string
// section, so the linker keeps both: the same text at two addresses.
// secondCopy() forms the second one's address. suffix() forms the address
// of "unique" inside it, which is a reference to neither string by its
// start, and "unique" alone is no string of the image.
.section __TEXT,__strxcopy,cstring_literals
L_copy: .asciz "audit unique"
.text
.p2align 2
.globl _secondCopy
_secondCopy:
    adrp x0, L_copy@PAGE
    add x0, x0, L_copy@PAGEOFF
    ret
.globl _suffix
_suffix:
    adrp x0, L_copy@PAGE
    add x0, x0, L_copy@PAGEOFF
    add x0, x0, #6
    ret
// The suffix address formed in one step.
.globl _suffixDirect
_suffixDirect:
    adrp x0, L_copy+6@PAGE
    add x0, x0, L_copy+6@PAGEOFF
    ret
.globl _writesString
_writesString:
    adrp x8, L_copy@PAGE
    add x8, x8, L_copy@PAGEOFF
    str x0, [x8]
    ret
