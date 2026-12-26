.text
.globl _start
.globl get_value
get_value:
    mov w0, 7
    ret
_start:
    bl get_value
    add w0, w0, #35
    mov x8, 93
    mov x0, 42
    svc #0
