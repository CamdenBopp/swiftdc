// Hand-written: a symbol that demangles as a `_read` accessor of
// ReadYield.Counter (`Counter.impostor.read : Swift.Int`) whose body is
// no ramp. It loads self.count into x1 and returns 5 in x0: no
// continuation, so nothing proves x1 is a yield.
.text
.globl _$s9ReadYield7CounterC8impostorSivr
.p2align 2
_$s9ReadYield7CounterC8impostorSivr:
    ldr x1, [x20, #0x10]
    mov x0, #5
    ret
