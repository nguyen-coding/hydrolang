.intel_syntax noprefix
.text
.globl _start
.globl check_align
check_align:
    mov rax, rsp
    and rax, 15
    cmp rax, 8
    sete al
    movzx eax, al
    ret
_start:
    call check_align
    cmp eax, 1
    jne .fail
    mov eax, 60
    mov edi, 42
    syscall
.fail:
    mov eax, 60
    mov edi, 1
    syscall
