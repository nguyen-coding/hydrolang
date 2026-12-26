.intel_syntax noprefix
.section .rodata
.align 8
the_answer:
    .quad 42
.text
.globl _start
.globl get_value
get_value:
    mov eax, 7
    ret
_start:
    call get_value
    add eax, 35
    mov edi, eax
    mov eax, 60
    syscall
