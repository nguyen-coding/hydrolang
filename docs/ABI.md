# Hydrolang — ABI and Target Specification

Canonical references (verify against primary sources before the backend
milestone — external documentation access was unavailable in Session 01):
*System V Application Binary Interface, AMD64 Architecture Processor
Supplement* (x86-64 psABI) and *Procedure Call Standard for the Arm®
64-bit Architecture (AAPCS64)*, plus the ELF Generic ABI. This document
records the decision-relevant extracts and the compatibility matrix.

## 1. Targets [Approved]

| Target triple | Hosts | Object format | Assembler | Linker |
|---|---|---|---|---|
| `x86_64-linux` | Linux x86-64 | ELF64 relocatable → static PIE/executable | GNU `as` | GNU `ld` |
| `aarch64-linux` | Linux AArch64 | ELF64 relocatable → static executable | GNU `as` (AArch64) | GNU `ld` (AArch64) |

**Decision [Proposed, ADR-001]:** one assembler dialect (GNU `as`) for both
targets. NASM is x86-only and cannot assemble AArch64, so a single-dialect
toolchain forces GNU `as` (or LLVM integrated-as, rejected for the
no-mandatory-LLVM rule in spirit, though LLVM tools are not banned as
optional substitutes). Windows PE/COFF and macOS Mach-O are **[Future]**;
ELF assumptions must not leak into the IR.

## 2. Function calling convention (per platform ABI)

Hydrolang functions follow the platform ABI so generated code interoperates
with assembled runtime/library code and, eventually, C objects.

### x86-64 (SysV AMD64)
- Integer/pointer args: `rdi, rsi, rdx, rcx, r8, r9`, then stack (8 bytes/slot).
- Floating args: `xmm0–xmm7`, then stack.
- Return: integer in `rax`, float in `xmm0` (struct rules in psABI).
- Stack: 16-byte aligned **before** `call`; at function entry
  `rsp % 16 == 8` (return address pushed). Callee-saved: `rbx, rbp, r12–r15`.
- Red zone: 128 bytes below `rsp` may be used by leaf functions only;
  Hydro-generated code must not rely on it across calls **[Proposed]**.
- Syscalls: `syscall` instruction, number in `rax`, args `rdi, rsi, rdx,
  r10, r8, r9`; clobbers `rcx`, `r11`.

### AArch64 (AAPCS64)
- Integer/pointer args: `x0–x7`, then stack (8-byte slots, 16-byte aligned SP).
- Floating/SIMD args: `v0–v7` (lower 64 bits for scalars).
- Return: integer in `x0`, float in `v0`.
- Frame pointer `x29`, link register `x30` (saved by functions making calls).
- Callee-saved: `x19–x28`, `v8–v15` (low 64 bits).
- Syscalls: `svc #0`, number in `x8`, args `x0–x5`, result in `x0`.

## 3. Program entry and exit (v0.1.0, no libc) [Proposed]

Backends emit `_start` (ELF entry symbol) in the runtime:
x86-64: call `main`, pass `rax` to exit syscall **60** (`exit`).
AArch64: call `main`, pass `x0` to `svc` with `x8 = 93` (`exit`).
`std.io.println` uses Linux `write` syscall (x86-64: 1; AArch64: 64),
fd 1, pointer/length of the literal in `.rodata`.
Process exit status is truncated to 8 bits by the kernel (both targets).

## 4. Data layout

Both targets: little-endian **[Approved]**, LP64 (8-byte pointers/`long`),
primitive sizes/alignments per `TYPE_SYSTEM.md`, struct layout per
`TYPE_SYSTEM.md` §3.3 — identical on both targets for the v0.1.0 type set.

## 5. Compatibility matrix

| Aspect | x86-64 SysV | AArch64 AAPCS64 | Same? |
|---|---|---|---|
| Endianness | little | little (default) | ✅ |
| Pointer size | 8 | 8 | ✅ |
| Integer arg regs | rdi rsi rdx rcx r8 r9 | x0–x7 | ❌ (count/order differ from x86-64 beyond 6 args) |
| FP arg regs | xmm0–xmm7 | v0–v7 | ❌ names/widths differ |
| Return regs | rax / xmm0 | x0 / v0 | ❌ |
| Stack alignment at call | 16 B | 16 B | ✅ |
| Frame/link regs | rbp (optional FP) | x29 FP, x30 LR | ❌ design differs |
| Callee-saved set | rbx rbp r12–r15 | x19–x28, v8–v15 low | ❌ |
| Syscall mechanism/numbers | `syscall`, rax=nr | `svc #0`, x8=nr | ❌ numbers differ (write 1 vs 64; exit 60 vs 93) |
| Division INT_MIN/-1 | traps (`idiv` #DE) | returns INT_MIN (`sdiv`) | ❌ known divergence → UB in spec |
| Float | SSE scalar (xmm) | NEON scalar (v) | ⚠️ IEEE754 same results, different regs/instructions |
| Atomicity of misaligned accesses | may work | may fault | ❌ never rely on misaligned access |
| Object file | ELF64 | ELF64 | ✅ same format, different machine code/relocs (`readelf -h` Machine field) |

Consequences: the IR (`ARCHITECTURE.md`) must be ABI-neutral (no physical
registers, no syscall numbers, no `idiv` semantics); each backend lowers
calls, frames, and syscalls independently. Cross-running requires an
emulator (`qemu-aarch64`) or real hardware — **neither was present in the
Session 01 sandbox**.

## 6. Environment evidence (Session 01)

The Session 01 sandbox (Debian 13 x86-64 VM) has **no** assembler, linker,
or binutils (`as`, `ld`, `readelf`, `objdump` all absent), so none of the
above could be exercised or verified locally. M0 (toolchain validation)
is therefore the gate for all backend work; installing
`binutils` (+ cross `binutils-aarch64-linux-gnu`, `qemu-user`) needs
explicit approval (do-not-install rule). See `IMPLEMENTATION_PLAN.md`.
