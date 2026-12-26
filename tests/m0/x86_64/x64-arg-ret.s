.intel_syntax noprefix
.text
.globl _start
.globl add_two
add_two:
    push rbx
    mov eax, edi
    add eax, esi
    pop rbx
    ret
_start:
    mov edi, 40
    mov esi, 2
    call add_two
    cmp eax, 42
    jne .fail
    mov eax, 60
    mov edi, 42
    syscall
.fail:
    mov eax, 60
    mov edi, 1
    syscall
