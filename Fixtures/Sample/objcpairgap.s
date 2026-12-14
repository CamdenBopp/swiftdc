; Hand-edited assembly, not compiler output. It is `clang -O0 -fobjc-arc -S`
; of this source, with the stores of two methods changed:
;
;   typedef struct { long a; long b; } GPPair;
;   typedef struct { long a; long pad; long b; } GPWide;
;   @interface GPBox : NSObject
;   - (GPPair)pairFrom:(long)x;
;   - (void)take:(void *)p;
;   - (void)gapped:(long)x;
;   - (void)narrow:(long)x;
;   @end
;   @implementation GPBox
;   - (GPPair)pairFrom:(long)x { return (GPPair){x, x + 1}; }
;   - (void)take:(void *)p { (void)p; }
;   - (void)gapped:(long)x { GPWide w; GPPair p = [self pairFrom:x]; [self take:&p]; (void)w; }
;   - (void)narrow:(long)x { GPPair p = [self pairFrom:x]; [self take:&p]; }
;   @end
;
; The compiler stores the result's two members at [sp, #16] and [sp, #24].
; Here the second goes to [sp, #32], so the two words are not neighbours
; and the 16 bytes at sp+16 whose address `take:` receives are NOT the
; whole result: `let local = r0` would be false. In -[GPBox narrow:] both
; members are stored as 32-bit words (`str w0`, `str w8`), so the local
; holds neither whole member. No compiler emits either; the file exists so
; the adjacent-slot and store-width guards have a test.
	.build_version macos, 27, 2	sdk_version 27, 2
	.section	__TEXT,__text,regular,pure_instructions
	.p2align	2                               ; -- Begin function -[GPBox pairFrom:]
"-[GPBox pairFrom:]":                   ; @"\01-[GPBox pairFrom:]"
	.cfi_startproc
; %bb.0:
	sub	sp, sp, #48
	.cfi_def_cfa_offset 48
	str	x0, [sp, #24]
	str	x1, [sp, #16]
	str	x2, [sp, #8]
	ldr	x8, [sp, #8]
	str	x8, [sp, #32]
	ldr	x8, [sp, #8]
	add	x8, x8, #1
	str	x8, [sp, #40]
	ldr	x0, [sp, #32]
	ldr	x1, [sp, #40]
	add	sp, sp, #48
	ret
	.cfi_endproc
                                        ; -- End function
	.p2align	2                               ; -- Begin function -[GPBox take:]
"-[GPBox take:]":                       ; @"\01-[GPBox take:]"
	.cfi_startproc
; %bb.0:
	sub	sp, sp, #32
	.cfi_def_cfa_offset 32
	str	x0, [sp, #24]
	str	x1, [sp, #16]
	str	x2, [sp, #8]
	add	sp, sp, #32
	ret
	.cfi_endproc
                                        ; -- End function
	.p2align	2                               ; -- Begin function -[GPBox gapped:]
"-[GPBox gapped:]":                     ; @"\01-[GPBox gapped:]"
	.cfi_startproc
; %bb.0:
	sub	sp, sp, #96
	stp	x29, x30, [sp, #80]             ; 16-byte Folded Spill
	add	x29, sp, #80
	.cfi_def_cfa w29, 16
	.cfi_offset w30, -8
	.cfi_offset w29, -16
	mov	x8, x1
                                        ; implicit-def: $x1
	stur	x0, [x29, #-8]
	stur	x8, [x29, #-16]
	stur	x2, [x29, #-24]
	ldur	x0, [x29, #-8]
	ldur	x2, [x29, #-24]
	bl	"_objc_msgSend$pairFrom:"
	mov	x8, x1
	ldr	x1, [sp, #8]                    ; 8-byte Folded Reload
	add	x2, sp, #16
	str	x0, [sp, #16]
	str	x8, [sp, #32]                    ; hand edit: was [sp, #24]
	ldur	x0, [x29, #-8]
	bl	"_objc_msgSend$take:"
	ldp	x29, x30, [sp, #80]             ; 16-byte Folded Reload
	add	sp, sp, #96
	ret
	.cfi_endproc
                                        ; -- End function
	.p2align	2                               ; -- Begin function -[GPBox narrow:]
"-[GPBox narrow:]":                     ; @"\01-[GPBox narrow:]"
	.cfi_startproc
; %bb.0:
	sub	sp, sp, #64
	stp	x29, x30, [sp, #48]             ; 16-byte Folded Spill
	add	x29, sp, #48
	.cfi_def_cfa w29, 16
	.cfi_offset w30, -8
	.cfi_offset w29, -16
	mov	x8, x1
                                        ; implicit-def: $x1
	stur	x0, [x29, #-8]
	stur	x8, [x29, #-16]
	str	x2, [sp, #24]
	ldur	x0, [x29, #-8]
	ldr	x2, [sp, #24]
	bl	"_objc_msgSend$pairFrom:"
	mov	x8, x1
	ldr	x1, [sp]                        ; 8-byte Folded Reload
	add	x2, sp, #8
	str	w0, [sp, #8]                     ; hand edit: was x0
	str	w8, [sp, #16]                    ; hand edit: was x8
	ldur	x0, [x29, #-8]
	bl	"_objc_msgSend$take:"
	ldp	x29, x30, [sp, #48]             ; 16-byte Folded Reload
	add	sp, sp, #64
	ret
	.cfi_endproc
                                        ; -- End function
	.section	__TEXT,__objc_classname,cstring_literals
l_OBJC_CLASS_NAME_:                     ; @OBJC_CLASS_NAME_
	.asciz	"GPBox"

	.section	__DATA,__objc_const
	.p2align	3, 0x0                          ; @"_OBJC_METACLASS_RO_$_GPBox"
__OBJC_METACLASS_RO_$_GPBox:
	.long	129                             ; 0x81
	.long	40                              ; 0x28
	.long	40                              ; 0x28
	.space	4
	.quad	0
	.quad	l_OBJC_CLASS_NAME_
	.quad	0
	.quad	0
	.quad	0
	.quad	0
	.quad	0

	.section	__DATA,__objc_data
	.globl	_OBJC_METACLASS_$_GPBox         ; @"OBJC_METACLASS_$_GPBox"
	.p2align	3, 0x0
_OBJC_METACLASS_$_GPBox:
	.quad	_OBJC_METACLASS_$_NSObject
	.quad	_OBJC_METACLASS_$_NSObject
	.quad	__objc_empty_cache
	.quad	0
	.quad	__OBJC_METACLASS_RO_$_GPBox

	.section	__TEXT,__objc_methname,cstring_literals
l_OBJC_METH_VAR_NAME_:                  ; @OBJC_METH_VAR_NAME_
	.asciz	"pairFrom:"

	.section	__TEXT,__objc_methtype,cstring_literals
l_OBJC_METH_VAR_TYPE_:                  ; @OBJC_METH_VAR_TYPE_
	.asciz	"{?=qq}24@0:8q16"

	.section	__TEXT,__objc_methname,cstring_literals
l_OBJC_METH_VAR_NAME_.1:                ; @OBJC_METH_VAR_NAME_.1
	.asciz	"take:"

	.section	__TEXT,__objc_methtype,cstring_literals
l_OBJC_METH_VAR_TYPE_.2:                ; @OBJC_METH_VAR_TYPE_.2
	.asciz	"v24@0:8^v16"

	.section	__TEXT,__objc_methname,cstring_literals
l_OBJC_METH_VAR_NAME_.3:                ; @OBJC_METH_VAR_NAME_.3
	.asciz	"gapped:"

	.section	__TEXT,__objc_methtype,cstring_literals
l_OBJC_METH_VAR_TYPE_.4:                ; @OBJC_METH_VAR_TYPE_.4
	.asciz	"v24@0:8q16"

	.section	__TEXT,__objc_methname,cstring_literals
l_OBJC_METH_VAR_NAME_.5:                ; @OBJC_METH_VAR_NAME_.5
	.asciz	"narrow:"

	.section	__DATA,__objc_const
	.p2align	3, 0x0                          ; @"_OBJC_$_INSTANCE_METHODS_GPBox"
__OBJC_$_INSTANCE_METHODS_GPBox:
	.long	24                              ; 0x18
	.long	4                               ; 0x4
	.quad	l_OBJC_METH_VAR_NAME_
	.quad	l_OBJC_METH_VAR_TYPE_
	.quad	"-[GPBox pairFrom:]"
	.quad	l_OBJC_METH_VAR_NAME_.1
	.quad	l_OBJC_METH_VAR_TYPE_.2
	.quad	"-[GPBox take:]"
	.quad	l_OBJC_METH_VAR_NAME_.3
	.quad	l_OBJC_METH_VAR_TYPE_.4
	.quad	"-[GPBox gapped:]"
	.quad	l_OBJC_METH_VAR_NAME_.5
	.quad	l_OBJC_METH_VAR_TYPE_.4
	.quad	"-[GPBox narrow:]"

	.p2align	3, 0x0                          ; @"_OBJC_CLASS_RO_$_GPBox"
__OBJC_CLASS_RO_$_GPBox:
	.long	128                             ; 0x80
	.long	8                               ; 0x8
	.long	8                               ; 0x8
	.space	4
	.quad	0
	.quad	l_OBJC_CLASS_NAME_
	.quad	__OBJC_$_INSTANCE_METHODS_GPBox
	.quad	0
	.quad	0
	.quad	0
	.quad	0

	.section	__DATA,__objc_data
	.globl	_OBJC_CLASS_$_GPBox             ; @"OBJC_CLASS_$_GPBox"
	.p2align	3, 0x0
_OBJC_CLASS_$_GPBox:
	.quad	_OBJC_METACLASS_$_GPBox
	.quad	_OBJC_CLASS_$_NSObject
	.quad	__objc_empty_cache
	.quad	0
	.quad	__OBJC_CLASS_RO_$_GPBox

	.section	__DATA,__objc_classlist,regular,no_dead_strip
	.p2align	3, 0x0                          ; @"OBJC_LABEL_CLASS_$"
l_OBJC_LABEL_CLASS_$:
	.quad	_OBJC_CLASS_$_GPBox

	.section	__DATA,__objc_imageinfo,regular,no_dead_strip
L_OBJC_IMAGE_INFO:
	.long	0
	.long	64

.subsections_via_symbols
