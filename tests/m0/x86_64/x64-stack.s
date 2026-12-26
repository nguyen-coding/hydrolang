.intel_syntax noprefix
.text
.globl _start
.globl seven_args
seven_args:
    mov eax, edi
    add eax, esi
    add eax, edx
    add eax, ecx
    add eax, r8d
    add eax, r9d
    add eax, dword [rsp + 4]
    ret
_start:
    mov edi, 1
    mov esi, 2
    mov edx, 3
    mov ecx, 4
    mov r8d, 5
    mov r9d, 6
    mov rax, 7
    push rax
    call seven_args
    add rsp, 8
    cmp eax, 28
    jne .fail
    mov eax, 60
    mov edi, 42
    syscall
.fail:
    mov eax, 60
    mov edi, 1
    syscall
