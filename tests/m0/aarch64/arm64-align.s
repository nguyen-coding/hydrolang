.text
.globl _start
.globl check_align
check_align:
    mov x0, sp
    and x0, x0, #15
    cmp x0, #0
    cset x0, eq
    ret
_start:
    bl check_align
    cmp x0, #1
    b.ne .fail
    mov x8, 93
    mov x0, 42
    svc #0
.fail:
    mov x8, 93
    mov x0, 1
    svc #0
