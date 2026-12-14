; clang -fobjc-arc -O2 -S of AsmRoot/AsmBase/AsmSub (each -mark returns 51,
; 53, 55; AsmBase's baseSuper is a real [super mark]), with two of
; AsmSub's `super` sends patched by hand (sprint #128):
; -[AsmSub otherReceiver:] stores x2 (`other`) where clang stored self:
;   Super2 {other, AsmSub} runs AsmBase's -mark on other, no super send.
; -[AsmSub otherSlot] loads AsmBase's superref where clang loaded
;   AsmSub's: Super2 {self, AsmBase} searches from AsmRoot (51), no
;   super send of AsmSub's.
	.build_version macos, 27, 2	sdk_version 27, 2
	.section	__TEXT,__text,regular,pure_instructions
	.p2align	2                               ; -- Begin function -[AsmRoot mark]
"-[AsmRoot mark]":                      ; @"\01-[AsmRoot mark]"
	.cfi_startproc
; %bb.0:
	mov	w0, #51                         ; =0x33
	ret
	.cfi_endproc
                                        ; -- End function
	.p2align	2                               ; -- Begin function -[AsmBase mark]
"-[AsmBase mark]":                      ; @"\01-[AsmBase mark]"
	.cfi_startproc
; %bb.0:
	mov	w0, #53                         ; =0x35
	ret
	.cfi_endproc
                                        ; -- End function
	.p2align	2                               ; -- Begin function -[AsmBase baseSuper]
"-[AsmBase baseSuper]":                 ; @"\01-[AsmBase baseSuper]"
	.cfi_startproc
; %bb.0:
	sub	sp, sp, #32
	stp	x29, x30, [sp, #16]             ; 16-byte Folded Spill
	add	x29, sp, #16
	.cfi_def_cfa w29, 16
	.cfi_offset w30, -8
	.cfi_offset w29, -16
Lloh0:
	adrp	x8, l_OBJC_CLASSLIST_SUP_REFS_$_@PAGE
Lloh1:
	ldr	x8, [x8, l_OBJC_CLASSLIST_SUP_REFS_$_@PAGEOFF]
	stp	x0, x8, [sp]
Lloh2:
	adrp	x8, _OBJC_SELECTOR_REFERENCES_@PAGE
Lloh3:
	ldr	x1, [x8, _OBJC_SELECTOR_REFERENCES_@PAGEOFF]
	mov	x0, sp
	bl	_objc_msgSendSuper2
	add	x0, x0, #10
	ldp	x29, x30, [sp, #16]             ; 16-byte Folded Reload
	add	sp, sp, #32
	ret
	.loh AdrpLdr	Lloh2, Lloh3
	.loh AdrpLdr	Lloh0, Lloh1
	.cfi_endproc
                                        ; -- End function
	.p2align	2                               ; -- Begin function -[AsmSub mark]
"-[AsmSub mark]":                       ; @"\01-[AsmSub mark]"
	.cfi_startproc
; %bb.0:
	mov	w0, #55                         ; =0x37
	ret
	.cfi_endproc
                                        ; -- End function
	.p2align	2                               ; -- Begin function -[AsmSub otherReceiver:]
"-[AsmSub otherReceiver:]":             ; @"\01-[AsmSub otherReceiver:]"
	.cfi_startproc
; %bb.0:
	sub	sp, sp, #32
	stp	x29, x30, [sp, #16]             ; 16-byte Folded Spill
	add	x29, sp, #16
	.cfi_def_cfa w29, 16
	.cfi_offset w30, -8
	.cfi_offset w29, -16
Lloh4:
	adrp	x8, l_OBJC_CLASSLIST_SUP_REFS_$_.3@PAGE
Lloh5:
	ldr	x8, [x8, l_OBJC_CLASSLIST_SUP_REFS_$_.3@PAGEOFF]
	stp	x2, x8, [sp]
Lloh6:
	adrp	x8, _OBJC_SELECTOR_REFERENCES_@PAGE
Lloh7:
	ldr	x1, [x8, _OBJC_SELECTOR_REFERENCES_@PAGEOFF]
	mov	x0, sp
	bl	_objc_msgSendSuper2
	add	x0, x0, #8
	ldp	x29, x30, [sp, #16]             ; 16-byte Folded Reload
	add	sp, sp, #32
	ret
	.loh AdrpLdr	Lloh6, Lloh7
	.loh AdrpLdr	Lloh4, Lloh5
	.cfi_endproc
                                        ; -- End function
	.p2align	2                               ; -- Begin function -[AsmSub otherSlot]
"-[AsmSub otherSlot]":                  ; @"\01-[AsmSub otherSlot]"
	.cfi_startproc
; %bb.0:
	sub	sp, sp, #32
	stp	x29, x30, [sp, #16]             ; 16-byte Folded Spill
	add	x29, sp, #16
	.cfi_def_cfa w29, 16
	.cfi_offset w30, -8
	.cfi_offset w29, -16
Lloh8:
	adrp	x8, l_OBJC_CLASSLIST_SUP_REFS_$_@PAGE
Lloh9:
	ldr	x8, [x8, l_OBJC_CLASSLIST_SUP_REFS_$_@PAGEOFF]
	stp	x0, x8, [sp]
Lloh10:
	adrp	x8, _OBJC_SELECTOR_REFERENCES_@PAGE
Lloh11:
	ldr	x1, [x8, _OBJC_SELECTOR_REFERENCES_@PAGEOFF]
	mov	x0, sp
	bl	_objc_msgSendSuper2
	add	x0, x0, #9
	ldp	x29, x30, [sp, #16]             ; 16-byte Folded Reload
	add	sp, sp, #32
	ret
	.loh AdrpLdr	Lloh10, Lloh11
	.loh AdrpLdr	Lloh8, Lloh9
	.cfi_endproc
                                        ; -- End function
	.section	__TEXT,__objc_classname,cstring_literals
l_OBJC_CLASS_NAME_:                     ; @OBJC_CLASS_NAME_
	.asciz	"AsmRoot"

	.section	__DATA,__objc_const
	.p2align	3, 0x0                          ; @"_OBJC_METACLASS_RO_$_AsmRoot"
__OBJC_METACLASS_RO_$_AsmRoot:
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
	.globl	_OBJC_METACLASS_$_AsmRoot       ; @"OBJC_METACLASS_$_AsmRoot"
	.p2align	3, 0x0
_OBJC_METACLASS_$_AsmRoot:
	.quad	_OBJC_METACLASS_$_NSObject
	.quad	_OBJC_METACLASS_$_NSObject
	.quad	__objc_empty_cache
	.quad	0
	.quad	__OBJC_METACLASS_RO_$_AsmRoot

	.section	__TEXT,__objc_methname,cstring_literals
l_OBJC_METH_VAR_NAME_:                  ; @OBJC_METH_VAR_NAME_
	.asciz	"mark"

	.section	__TEXT,__objc_methtype,cstring_literals
l_OBJC_METH_VAR_TYPE_:                  ; @OBJC_METH_VAR_TYPE_
	.asciz	"q16@0:8"

	.section	__DATA,__objc_const
	.p2align	3, 0x0                          ; @"_OBJC_$_INSTANCE_METHODS_AsmRoot"
__OBJC_$_INSTANCE_METHODS_AsmRoot:
	.long	24                              ; 0x18
	.long	1                               ; 0x1
	.quad	l_OBJC_METH_VAR_NAME_
	.quad	l_OBJC_METH_VAR_TYPE_
	.quad	"-[AsmRoot mark]"

	.p2align	3, 0x0                          ; @"_OBJC_CLASS_RO_$_AsmRoot"
__OBJC_CLASS_RO_$_AsmRoot:
	.long	128                             ; 0x80
	.long	8                               ; 0x8
	.long	8                               ; 0x8
	.space	4
	.quad	0
	.quad	l_OBJC_CLASS_NAME_
	.quad	__OBJC_$_INSTANCE_METHODS_AsmRoot
	.quad	0
	.quad	0
	.quad	0
	.quad	0

	.section	__DATA,__objc_data
	.globl	_OBJC_CLASS_$_AsmRoot           ; @"OBJC_CLASS_$_AsmRoot"
	.p2align	3, 0x0
_OBJC_CLASS_$_AsmRoot:
	.quad	_OBJC_METACLASS_$_AsmRoot
	.quad	_OBJC_CLASS_$_NSObject
	.quad	__objc_empty_cache
	.quad	0
	.quad	__OBJC_CLASS_RO_$_AsmRoot

	.globl	_OBJC_CLASS_$_AsmBase           ; @"OBJC_CLASS_$_AsmBase"
	.p2align	3, 0x0
_OBJC_CLASS_$_AsmBase:
	.quad	_OBJC_METACLASS_$_AsmBase
	.quad	_OBJC_CLASS_$_AsmRoot
	.quad	__objc_empty_cache
	.quad	0
	.quad	__OBJC_CLASS_RO_$_AsmBase

	.section	__DATA,__objc_superrefs,regular,no_dead_strip
	.p2align	3, 0x0                          ; @"OBJC_CLASSLIST_SUP_REFS_$_"
l_OBJC_CLASSLIST_SUP_REFS_$_:
	.quad	_OBJC_CLASS_$_AsmBase

	.section	__DATA,__objc_selrefs,literal_pointers,no_dead_strip
	.p2align	3, 0x0                          ; @OBJC_SELECTOR_REFERENCES_
_OBJC_SELECTOR_REFERENCES_:
	.quad	l_OBJC_METH_VAR_NAME_

	.section	__TEXT,__objc_classname,cstring_literals
l_OBJC_CLASS_NAME_.1:                   ; @OBJC_CLASS_NAME_.1
	.asciz	"AsmBase"

	.section	__DATA,__objc_const
	.p2align	3, 0x0                          ; @"_OBJC_METACLASS_RO_$_AsmBase"
__OBJC_METACLASS_RO_$_AsmBase:
	.long	129                             ; 0x81
	.long	40                              ; 0x28
	.long	40                              ; 0x28
	.space	4
	.quad	0
	.quad	l_OBJC_CLASS_NAME_.1
	.quad	0
	.quad	0
	.quad	0
	.quad	0
	.quad	0

	.section	__DATA,__objc_data
	.globl	_OBJC_METACLASS_$_AsmBase       ; @"OBJC_METACLASS_$_AsmBase"
	.p2align	3, 0x0
_OBJC_METACLASS_$_AsmBase:
	.quad	_OBJC_METACLASS_$_NSObject
	.quad	_OBJC_METACLASS_$_AsmRoot
	.quad	__objc_empty_cache
	.quad	0
	.quad	__OBJC_METACLASS_RO_$_AsmBase

	.section	__TEXT,__objc_methname,cstring_literals
l_OBJC_METH_VAR_NAME_.2:                ; @OBJC_METH_VAR_NAME_.2
	.asciz	"baseSuper"

	.section	__DATA,__objc_const
	.p2align	3, 0x0                          ; @"_OBJC_$_INSTANCE_METHODS_AsmBase"
__OBJC_$_INSTANCE_METHODS_AsmBase:
	.long	24                              ; 0x18
	.long	2                               ; 0x2
	.quad	l_OBJC_METH_VAR_NAME_
	.quad	l_OBJC_METH_VAR_TYPE_
	.quad	"-[AsmBase mark]"
	.quad	l_OBJC_METH_VAR_NAME_.2
	.quad	l_OBJC_METH_VAR_TYPE_
	.quad	"-[AsmBase baseSuper]"

	.p2align	3, 0x0                          ; @"_OBJC_CLASS_RO_$_AsmBase"
__OBJC_CLASS_RO_$_AsmBase:
	.long	128                             ; 0x80
	.long	8                               ; 0x8
	.long	8                               ; 0x8
	.space	4
	.quad	0
	.quad	l_OBJC_CLASS_NAME_.1
	.quad	__OBJC_$_INSTANCE_METHODS_AsmBase
	.quad	0
	.quad	0
	.quad	0
	.quad	0

	.section	__DATA,__objc_data
	.globl	_OBJC_CLASS_$_AsmSub            ; @"OBJC_CLASS_$_AsmSub"
	.p2align	3, 0x0
_OBJC_CLASS_$_AsmSub:
	.quad	_OBJC_METACLASS_$_AsmSub
	.quad	_OBJC_CLASS_$_AsmBase
	.quad	__objc_empty_cache
	.quad	0
	.quad	__OBJC_CLASS_RO_$_AsmSub

	.section	__DATA,__objc_superrefs,regular,no_dead_strip
	.p2align	3, 0x0                          ; @"OBJC_CLASSLIST_SUP_REFS_$_.3"
l_OBJC_CLASSLIST_SUP_REFS_$_.3:
	.quad	_OBJC_CLASS_$_AsmSub

	.section	__TEXT,__objc_classname,cstring_literals
l_OBJC_CLASS_NAME_.4:                   ; @OBJC_CLASS_NAME_.4
	.asciz	"AsmSub"

	.section	__DATA,__objc_const
	.p2align	3, 0x0                          ; @"_OBJC_METACLASS_RO_$_AsmSub"
__OBJC_METACLASS_RO_$_AsmSub:
	.long	129                             ; 0x81
	.long	40                              ; 0x28
	.long	40                              ; 0x28
	.space	4
	.quad	0
	.quad	l_OBJC_CLASS_NAME_.4
	.quad	0
	.quad	0
	.quad	0
	.quad	0
	.quad	0

	.section	__DATA,__objc_data
	.globl	_OBJC_METACLASS_$_AsmSub        ; @"OBJC_METACLASS_$_AsmSub"
	.p2align	3, 0x0
_OBJC_METACLASS_$_AsmSub:
	.quad	_OBJC_METACLASS_$_NSObject
	.quad	_OBJC_METACLASS_$_AsmBase
	.quad	__objc_empty_cache
	.quad	0
	.quad	__OBJC_METACLASS_RO_$_AsmSub

	.section	__TEXT,__objc_methname,cstring_literals
l_OBJC_METH_VAR_NAME_.5:                ; @OBJC_METH_VAR_NAME_.5
	.asciz	"otherReceiver:"

	.section	__TEXT,__objc_methtype,cstring_literals
l_OBJC_METH_VAR_TYPE_.6:                ; @OBJC_METH_VAR_TYPE_.6
	.asciz	"q24@0:8@16"

	.section	__TEXT,__objc_methname,cstring_literals
l_OBJC_METH_VAR_NAME_.7:                ; @OBJC_METH_VAR_NAME_.7
	.asciz	"otherSlot"

	.section	__DATA,__objc_const
	.p2align	3, 0x0                          ; @"_OBJC_$_INSTANCE_METHODS_AsmSub"
__OBJC_$_INSTANCE_METHODS_AsmSub:
	.long	24                              ; 0x18
	.long	3                               ; 0x3
	.quad	l_OBJC_METH_VAR_NAME_
	.quad	l_OBJC_METH_VAR_TYPE_
	.quad	"-[AsmSub mark]"
	.quad	l_OBJC_METH_VAR_NAME_.5
	.quad	l_OBJC_METH_VAR_TYPE_.6
	.quad	"-[AsmSub otherReceiver:]"
	.quad	l_OBJC_METH_VAR_NAME_.7
	.quad	l_OBJC_METH_VAR_TYPE_
	.quad	"-[AsmSub otherSlot]"

	.p2align	3, 0x0                          ; @"_OBJC_CLASS_RO_$_AsmSub"
__OBJC_CLASS_RO_$_AsmSub:
	.long	128                             ; 0x80
	.long	8                               ; 0x8
	.long	8                               ; 0x8
	.space	4
	.quad	0
	.quad	l_OBJC_CLASS_NAME_.4
	.quad	__OBJC_$_INSTANCE_METHODS_AsmSub
	.quad	0
	.quad	0
	.quad	0
	.quad	0

	.section	__DATA,__objc_classlist,regular,no_dead_strip
	.p2align	3, 0x0                          ; @"OBJC_LABEL_CLASS_$"
l_OBJC_LABEL_CLASS_$:
	.quad	_OBJC_CLASS_$_AsmRoot
	.quad	_OBJC_CLASS_$_AsmBase
	.quad	_OBJC_CLASS_$_AsmSub

	.section	__DATA,__objc_imageinfo,regular,no_dead_strip
L_OBJC_IMAGE_INFO:
	.long	0
	.long	64

.subsections_via_symbols
