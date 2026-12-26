.intel_syntax noprefix
.section .rodata
.align 4
the_answer:
    .long 42
.text
.globl _start
_start:
    lea rax, [the_answer]            # R_X86_64_32S relocation on symbol address
    mov eax, dword [rax - 4]         # GNU as +4 quirk: [rax-4] -> [rax], loads 42
    mov edi, eax                     # exit status = loaded value (42), not a constant
    mov eax, 60
    syscall
