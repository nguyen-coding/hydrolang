.intel_syntax noprefix
.text
.globl _start
_start:
    call missing_sym
    mov eax, 60
    mov edi, 1
    syscall
