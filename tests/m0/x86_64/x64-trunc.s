.intel_syntax noprefix
.text
.globl _start
.globl main
main:
    mov eax, 300
    ret
_start:
    call main
    mov edi, eax
    mov eax, 60
    syscall
