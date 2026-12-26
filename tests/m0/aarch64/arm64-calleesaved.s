.text
.globl _start
.globl callee_uses_x19
callee_uses_x19:
    str x19, [sp, -16]!
    mov x19, 0xAAAAAAAAAAAAAAAA
    mov x0, x19
    ldr x19, [sp], #16
    ret
_start:
    mov x19, 0x1111111111111111
    bl callee_uses_x19
    mov x2, 0x1111111111111111
    cmp x19, x2
    b.ne .fail
    mov x8, 93
    mov x0, 42
    svc #0
.fail:
    mov x8, 93
    mov x0, 1
    svc #0
