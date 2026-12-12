// Hand-written: two symbols on one word of __data, and a store to it.
// Neither name is the variable's, so the store keeps its address.
// _writeLabelled stores to a word whose only symbol is a compiler-style
// label (`_gTable.cold`), which is no variable either.
// _writeCustom stores to `_gCustom` in `__DATA,__custom`, a section
// whose symbols are not taken as variables.
// _writeBoth stores a pair at `_gLeft`: one instruction writes gLeft
// and gRight, the next word. _readBoth loads the same pair.
// _passPage passes a bare page base (`adrp` with no `add`) to
// _usePage, which stores 16 bytes into it: gPair[1]. The page is where
// gCounter starts, but nothing here forms gCounter's address.
// _storeAndPassPage also stores through the bare page (a write to
// gCounter) before passing it: still no address formed.
.data
.p2align 3
.globl _gFirstName, _gSecondName
_gFirstName:
_gSecondName:
    .quad 0
.globl _gTable.cold
_gTable.cold:
    .quad 0
.globl _gLeft, _gRight
_gLeft:
    .quad 0
_gRight:
    .quad 0
.section __DATA,__custom
.p2align 3
.globl _gCustom
_gCustom:
    .quad 0
.text
.globl _writeAliased, _writeLabelled, _writeCustom, _writeBoth, _readBoth, _passPage, _usePage, _storeAndPassPage
.p2align 2
_writeAliased:
    adrp x8, _gFirstName@PAGE
    str x0, [x8, _gFirstName@PAGEOFF]
    ret
_writeLabelled:
    adrp x8, _gTable.cold@PAGE
    str x0, [x8, _gTable.cold@PAGEOFF]
    ret
_writeCustom:
    adrp x8, _gCustom@PAGE
    str x0, [x8, _gCustom@PAGEOFF]
    ret
_writeBoth:
    adrp x8, _gLeft@PAGE
    add x8, x8, _gLeft@PAGEOFF
    stp x0, x1, [x8]
    ret
_readBoth:
    adrp x8, _gLeft@PAGE
    add x8, x8, _gLeft@PAGEOFF
    ldp x0, x1, [x8]
    ret
_passPage:
    adrp x1, _gCounter@PAGE
    b _usePage
_usePage:
    str x0, [x1, #0x10]
    ret
_storeAndPassPage:
    adrp x1, _gCounter@PAGE
    str x0, [x1]
    b _usePage
