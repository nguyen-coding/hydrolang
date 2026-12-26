.text
.globl _start
.globl main
main:
    mov x0, 300
    ret
_start:
    bl main
    mov x8, 93
    svc #0
