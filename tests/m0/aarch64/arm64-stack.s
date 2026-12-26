.text
.globl _start
.globl nine_args
nine_args:
    add w0, w0, w1
    add w0, w0, w2
    add w0, w0, w3
    add w0, w0, w4
    add w0, w0, w5
    add w0, w0, w6
    add w0, w0, w7
    ldr w8, [sp]
    add w0, w0, w8
    ret
_start:
    mov x0, 1
    mov x1, 2
    mov x2, 3
    mov x3, 4
    mov x4, 5
    mov x5, 6
    mov x6, 7
    mov x7, 8
    mov x9, 9
    sub sp, sp, #16
    str x9, [sp]
    bl nine_args
    add sp, sp, #16
    cmp x0, 45
    b.ne .fail
    mov x8, 93
    mov x0, 42
    svc #0
.fail:
    mov x8, 93
    mov x0, 1
    svc #0
