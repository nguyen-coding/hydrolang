# Hydrolang — ABI and Target Specification (Session 01.1 freeze: SPECIFIED, not VERIFIED)

- **Purpose:** per-architecture calling conventions, entry/link model,
  assembler dialects, symbol naming, and the compatibility matrix.
- **Scope:** Linux ELF targets only. Windows/macOS/BSD are out of scope
  until each has a defined ABI + verified toolchain (`PRD.md` §4.2).
- **Status:** SPECIFIED (HYD-DEC-001/003). **Not VERIFIED** — no
  assembler/linker exists in the Session 01/01.1 sandbox; M0 is the
  verification experiment (§7).
- **Verification:** ABI test plan §7 + `TESTING_STRATEGY.md` §2.

Canonical references (URLs/sections recorded in `DECISION_LOG.md` §5;
re-verify at M0): *System V Application Binary Interface, AMD64
Architecture Processor Supplement* (x86-64 psABI) and *Procedure Call
Standard for the Arm® 64-bit Architecture (AAPCS64, IHI 0055)*, plus the
ELF Generic ABI. Syscall numbers below were verified Session 01.1 against
the Linux kernel sources (`syscall_64.tbl`, `asm-generic/unistd.h`).

## 1. Targets and toolchain [DECIDED — HYD-DEC-001/003]

| Target triple | Hosts | Object format | Assembler | Linker |
|---|---|---|---|---|
| `x86_64-linux` | Linux x86-64 | ELF64 relocatable → **static non-PIE** executable | GNU `as` (x86-64) | GNU `ld` (x86-64) |
| `aarch64-linux` | Linux AArch64 | ELF64 relocatable → **static non-PIE** executable | GNU `as` (AArch64) | GNU `ld` (AArch64) |

- **Executable type [DECIDED]:** static, non-PIE, no `PT_INTERP`, entry
  symbol `_start`, default `ld` text base. Static-PIE and dynamic linking
  are DEFERRED — do not claim either works until M0/M5/M6 verify the
  exact `ld` invocation on both targets.
- **Assembler dialects [DECIDED — never mix NASM syntax]:** GNU `as` on
  both targets. x86-64 backend output begins `.intel_syntax noprefix`;
  AArch64 output uses GNU-as default syntax (no directive). NASM/YASM
  syntax is forbidden in backend output.
- Windows PE/COFF and macOS Mach-O are DEFERRED; ELF assumptions must not
  leak into the IR.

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
  Hydro-generated code must not rely on it across calls **[DECIDED]**
  (backends allocate real frame slots for locals/spills).
- Caller-saved (volatile): `rax, rcx, rdx, rsi, rdi, r8–r11, xmm0–xmm15`.
  Struct return/argument classification follows the psABI; v0.1.0 restricts
  structs passed/returned by value to ≤16 bytes in registers or by hidden
  pointer per psABI — **backend must record which rule M5 implements**;
  large-struct-by-value is DEFERRED if it risks correctness (see §7).
- Syscalls: `syscall` instruction, number in `rax`, args `rdi, rsi, rdx,
  r10, r8, r9`; clobbers `rcx`, `r11`.

### AArch64 (AAPCS64)
- Integer/pointer args: `x0–x7`, then stack (8-byte slots, 16-byte aligned SP).
- Floating/SIMD args: `v0–v7` (lower 64 bits for scalars).
- Return: integer in `x0`, float in `v0`.
- Frame pointer `x29`, link register `x30` (saved by functions making calls).
- Callee-saved: `x19–x28`, `v8–v15` (low 64 bits).
- Syscalls: `svc #0`, number in `x8`, args `x0–x5`, result in `x0`.

## 3. Program entry and exit (v0.1.0, no libc) [DECIDED — HYD-DEC-003]

The runtime (not the backend) provides `_start`, the ELF entry symbol
(`RUNTIME_AND_STDLIB.md` §3): it calls `main`, then exits with `main`'s
`i32` result — x86-64: `mov edi, eax; mov eax, 60; syscall` (`exit`);
AArch64: `mov x8, 93; svc #0` with result in `x0` (`exit`).
`std.io.println(ptr, len)` (Assembly stdlib, linked on import) uses Linux
`write` (x86-64: 1; AArch64: 64), fd 1.
Process exit status is truncated to 8 bits by the kernel (both targets);
`main` returning 300 therefore exits with status 44 — a test case (M0/M5).

**Minimal entry-point design (normative shapes; verified at M0):**

```asm
@ x86-64 (GNU as, .intel_syntax noprefix)
    .text
    .globl _start
_start:
    call main
    mov edi, eax
    mov eax, 60
    syscall
```

```asm
@ AArch64 (GNU as, default syntax)
    .text
    .globl _start
_start:
    bl main
    mov x8, 93
    svc #0
```

## 4. Data layout

Both targets: little-endian **[DECIDED]**, LP64 (8-byte pointers/`long`),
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

## 6. Symbols, relocations, linking [DECIDED — HYD-DEC-003]

- **Symbol naming:** ELF symbol = mangled Hydrolang name:
  `<module_path_joined_by_underscore>__<name>` in the linker symbol for
  non-entry functions (e.g. module `std.io`, fn `println` →
  `std_io__println`); a module-level `main` becomes plain `main`; runtime
  symbols are `hydro_rt_*` / `_start`; compiler-internal Assembly symbols
  are `hydro_<module>_<fn>`. String literals: `.Lhydro_str<N>` local labels
  in `.rodata`. Module path segments are lowercase identifiers, so no
  escaping is needed in v0.1.0.
- **Relocations:** x86-64: `R_X86_64_PC32` for calls/data, PLT32 avoided
  (static non-PIE link, direct calls). AArch64: `R_AARCH64_CALL26`,
  `R_AARCH64_ADR_PREL_PG_HI21/LO12` page references for `.rodata` access.
  Exact emitted forms are frozen by M5/M6 golden `.s` fixtures.
- **Linking (exact assumption, to verify at M0):**
  `ld -o <out> <objects...>` with default script, static non-PIE, entry
  `_start`. No libc, no dynamic loader, no `PT_INTERP`. If default-script
  placement interferes (e.g. `.note.GNU-stack` warnings), M0 records the
  minimal script/flags fix as a decision-log amendment — backends must
  emit `.section .note.GNU-stack,"",@progbits` to silence stack-exec marks.

## 7. ABI verification test plan (executed at M0/M5/M6 — not yet run)

1. M0: `_start`→exit 42 on both targets; `readelf -h` Machine/Entry checks.
2. Call/return: `add(40,2)` called across the ABI boundary, both targets.
3. Args > register count (7th integer arg on x86-64 stack slot; 9th on
   AArch64) — M5/M6 fixtures.
4. Float arg/return (`f64` in `xmm0`/`v0`).
5. Callee-saved preservation: caller sets sentinels, callee clobbers
   caller-saved only, caller verifies.
6. Struct layout probe: compiled program checks size/alignment/field
   offsets for §4 structs (via returned constants) on both targets.
7. Exit-status truncation: `main` returns 300 → shell sees 44.
8. Stack alignment: function asserts `rsp/x29`-derived alignment at entry.

## 8. Environment evidence (Sessions 01/01.1)

The Session 01 sandbox (Debian 13 x86-64 VM) has **no** assembler, linker,
or binutils (`as`, `ld`, `readelf`, `objdump` all absent), so none of the
above could be exercised or verified locally. M0 (toolchain validation)
is therefore the gate for all backend work; installing
`binutils` (+ cross `binutils-aarch64-linux-gnu`, `qemu-user`) needs
explicit approval (do-not-install rule). See `IMPLEMENTATION_PLAN.md`.

## 9. References

| # | Title / org | URL | Supports |
|---|---|---|---|
| R1 | System V ABI, AMD64 Supplement — x86-64 psABI project | https://gitlab.com/x86-psABIs/x86-64-ABI | §2 SysV regs/alignment/stack |
| R2 | AAPCS64 (IHI 0055) — Arm | https://developer.arm.com/documentation/ihi0055/latest/ | §2 AAPCS64 regs/x29/x30 |
| R3 | Linux kernel `syscall_64.tbl` — kernel.org (GitHub mirror) | https://raw.githubusercontent.com/torvalds/linux/master/arch/x86/entry/syscalls/syscall_64.tbl | §3 x86-64 numbers (write 1, mmap 9, exit 60) — **fetched & verified Session 01.1** |
| R4 | Linux kernel `asm-generic/unistd.h` — kernel.org | https://raw.githubusercontent.com/torvalds/linux/master/include/uapi/asm-generic/unistd.h | §3 AArch64 numbers (write 64, exit 93, mmap 222) — **fetched & verified Session 01.1** |
| R5 | Linux man-pages `exit(2)` — man7.org | https://www.man7.org/linux/man-pages/man2/exit.2.html | §3 exit semantics/truncation |

R1/R2 were reached (HTTP 200/301) Session 01.1 but their full text is
large/PDF-based; **re-verify §2 details against the primary PDFs at M0**
before freezing backend golden files. That is tracked as P1-1.
