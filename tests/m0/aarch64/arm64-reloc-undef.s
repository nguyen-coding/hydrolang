.text
.globl _start
_start:
    bl missing_sym
    mov x8, 93
    mov x0, 1
    svc #0
