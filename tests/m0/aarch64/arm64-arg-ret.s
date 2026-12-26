.text
.globl _start
.globl add_two
add_two:
    add w0, w0, w1
    ret
_start:
    mov x0, 40
    mov x1, 2
    bl add_two
    cmp x0, 42
    b.ne .fail
    mov x8, 93
    mov x0, 42
    svc #0
.fail:
    mov x8, 93
    mov x0, 1
    svc #0
