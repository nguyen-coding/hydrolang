.intel_syntax noprefix
.section .rodata
.align 4
the_answer:
    .long 42
.text
.globl _start
_start:
    lea rax, [the_answer]
    mov eax, 42
    mov edi, eax
    mov eax, 60
    syscall
