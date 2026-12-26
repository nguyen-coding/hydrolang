.intel_syntax noprefix
.text
.globl _start
_start:
    mov eax, 60
    mov edi, 42
    syscall
