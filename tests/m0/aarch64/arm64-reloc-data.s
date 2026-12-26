.section .rodata
.align 3
the_answer:
    .quad 42
.text
.globl _start
_start:
    adrp x0, the_answer
    add x0, x0, :lo12:the_answer
    ldr w0, [x0]
    mov x8, 93
    mov x0, 42
    svc #0
