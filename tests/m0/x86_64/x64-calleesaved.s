.intel_syntax noprefix
.text
.globl _start
.globl callee_uses_rbx
callee_uses_rbx:
    push rbx
    mov rbx, 0xAAAAAAAAAAAAAAAA
    mov rax, rbx
    pop rbx
    ret
_start:
    mov rbx, 0x1111111111111111
    call callee_uses_rbx
    mov rax, 0x1111111111111111
    cmp rbx, rax
    jne .fail
    mov eax, 60
    mov edi, 42
    syscall
.fail:
    mov eax, 60
    mov edi, 1
    syscall
