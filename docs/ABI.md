# Hydrolang — ABI and Target Specification (Session 01.2 revision: SPECIFIED, not VERIFIED)

- **Purpose:** per-architecture calling conventions, entry/link model,
  assembler dialects, symbol naming, and the compatibility matrix — enough
  for independent x86-64 and AArch64 backend implementations.
- **Scope:** Linux ELF targets only. Windows/macOS/BSD are out of scope
  until each has a defined ABI + verified toolchain (`PRD.md` §4.2).
- **Status:** SPECIFIED (HYD-DEC-001/003 as amended by HYD-DEC-018).
  **Not VERIFIED** — no assembler/linker exists in the Session 01/01.1/01.2
  environments (01.2 host: Windows x64, no `as`/`ld` on PATH, no WSL distro);
  M0 is the verification experiment (§8). Statements below separate normative
  Hydrolang rules from platform facts awaiting M0 confirmation.
- **Verification:** ABI test plan §8 + `TESTING_STRATEGY.md`; M0/M5/M6.

Canonical references (`DECISION_LOG.md` §3): *System V AMD64 psABI*
(x86-64) and *AAPCS64 (IHI 0055)* (AArch64), ELF Generic ABI, Linux syscall
tables. Syscall numbers were verified Session 01.1 against kernel sources
(R3/R4); register-level rules are SPECIFIED from those documents and are
re-verified against the primary texts at M0 (tracked item P1-1, §9).

## 1. Targets and toolchain [DECIDED — HYD-DEC-001/003]

| Target triple | Hosts | Object format | Assembler | Linker |
|---|---|---|---|---|
| `x86_64-linux` | Linux x86-64 | ELF64 relocatable → **static non-PIE** executable | GNU `as` (x86-64) | GNU `ld` (x86-64) |
| `aarch64-linux` | Linux AArch64 | ELF64 relocatable → **static non-PIE** executable | GNU `as` (AArch64) | GNU `ld` (AArch64) |

- **Executable type [DECIDED]:** static, non-PIE, no `PT_INTERP`, entry
  symbol `_start`, default `ld` text base. Static-PIE and dynamic linking
  are DEFERRED — neither may be claimed to work until M0/M5/M6 verify the
  exact `ld` invocation on both targets.
- **Assembler dialects [DECIDED — never mix NASM syntax]:** GNU `as` on both
  targets. x86-64 backend output begins with `.intel_syntax noprefix`;
  AArch64 output uses GNU-as default syntax (baseline `.arch armv8-a`).
  NASM/YASM syntax is forbidden in backend output.
- Windows PE/COFF and macOS Mach-O are DEFERRED; ELF assumptions must not
  leak into the IR.

## 2. Calling conventions

Hydrolang scalar arguments/returns follow the platform ABI exactly.
Struct-by-value uses the Hydrolang rule of §2.3 on both targets (a defined
subset of each platform's aggregate rules, HYD-DEC-018). Variadic functions
do not exist in v0.1.0 (`HYDRO_IR.md` §4.4): there is no `%al`-style variadic
register protocol to implement, and declaring one is out of scope.

### 2.1 x86-64 (System V AMD64) — normative Hydrolang rules

- **Integer/pointer arguments** (classes INTEGER): registers in order
  `rdi, rsi, rdx, rcx, r8, r9`; the 7th and later integer-class arguments go
  on the stack, 8 bytes per slot, first stack argument at the lowest address
  (it is `[rsp]` at the call site before `call` pushes the return address —
  callers push right-to-left so it ends lowest; the callee therefore finds
  it at `[rsp+8]` on entry, the next at `[rsp+16]`, and so on).
- **Floating arguments** (classes SSE/SSEUP scalar): `xmm0`–`xmm7` (low 32
  bits for `f32`, low 64 for `f64`), then stack slots of 8 bytes each with
  the value in the low bits (Hydrolang stack-slot rule, §2.3 note).
- Integer and floating argument sequences are independent: the k-th
  integer-class argument uses the k-th integer register, likewise floats.
- **Returns:** integer/pointer in `rax`; `f32`/`f64` in `xmm0`. Sub-64-bit
  integer returns are **zero-extended** by the callee into the full register
  for unsigned/`bool`/`char`, **sign-extended** for signed types
  (Hydrolang rule — the psABI leaves upper bits unspecified; Hydrolang
  defines them so generated code may rely on extension, and callers may
  also simply read the declared width). Arguments narrower than 64 bits
  are extended the same way by the caller.
- **Stack alignment:** `rsp` is 16-byte aligned **before** a `call`; at
  function entry `rsp % 16 == 8` (return address). Every Hydrolang stack
  frame maintains this invariant at every call it makes.
- **Saved registers:** callee-saved `rbx, rbp, r12–r15` (preserved by any
  function using them); caller-saved `rax, rcx, rdx, rsi, rdi, r8–r11,
  xmm0–xmm15`. `rbp` as frame pointer is optional; if a backend uses it as
  a general register it must still preserve the caller's value.
- **Red zone:** 128 bytes below `rsp` exist but Hydrolang-generated code
  must not rely on it across calls (backends allocate real frame slots for
  locals/spills) [DECIDED].
- **Syscalls:** `syscall` instruction; number in `rax`; args `rdi, rsi, rdx,
  r10, r8, r9`; clobbers `rcx` and `r11`; result in `rax`.

### 2.2 AArch64 (AAPCS64) — normative Hydrolang rules

- **Integer/pointer arguments:** registers `x0`–`x7`; the 9th and later
  integer-class arguments go on the stack at `[sp + 8k]` (8-byte slots,
  increasing addresses with argument order, `sp` 16-byte aligned).
- **Floating/SIMD arguments:** `v0`–`v7` (lower 32 bits written for `f32`,
  lower 64 for `f64`); then stack slots as above. Sequences independent.
- **Returns:** integer/pointer in `x0`; float in `v0`. Sub-64-bit results
  extended exactly as §2.1 (zero for unsigned/`bool`/`char`, sign for
  signed) — Hydrolang rule, both targets.
- **Stack alignment:** `sp` is 16-byte aligned at every public call
  boundary (before and at entry). Backends pad frames to maintain this.
- **Saved registers:** `x19`–`x28` callee-saved; `x29` = frame pointer,
  `x30` = link register (saved by every non-leaf function before calls).
  `v8`–`v15` low 64 bits are callee-saved; upper halves of `v8`–`v15` are
  **not** preserved by the ABI — a backend needing wide NEON values across
  calls must treat `v8`–`v15` upper halves as volatile. Caller-saved:
  `x0`–`x18` (except `x29`), `v0`–`v31` generally.
- **Syscalls:** `svc #0`; number in `x8`; args `x0`–`x5`; result in `x0`.

### 2.3 Structs by value (both targets, HYD-DEC-018) [DECIDED]

Platform register classification of aggregates (SysV eightbyte classes;
AAPCS64 HFA/16-byte rules) is **not** used in v0.1.0. Instead, uniformly:

- **Struct argument:** the caller materializes a copy of the struct value
  in a caller-owned temporary (stack slot or static) and passes its address
  as an ordinary **pointer-class argument in the declared argument
  position** (it consumes the next integer-class slot/register — it does not
  shift other arguments' classes). The callee treats the pointee as
  read-only: parameters are immutable bindings (`GRAMMAR.md` §6), so no
  legal Hydrolang code writes through it. This matches the platforms'
  own "passed by reference to a copy" forms (SysV MEMORY class; AAPCS64
  composites > 16 bytes) extended to all sizes in v0.1.0.
- **Struct return:** the caller allocates a hidden result slot and passes
  its address as the first hidden integer-class argument **before** all
  declared arguments: x86-64 → `rdi` (declared integer args then start at
  `rsi`), AArch64 → `x8` (the indirect-result register; declared integer
  args still start at `x0`). The callee writes the full struct value to
  `*hidden`, and returns the hidden pointer itself in `rax`/`x0`; callers
  ignore that register. (Both placements are the platforms' standard
  indirect-return mechanisms.)
- **Consequences:** no size limit on by-value structs beyond stack/static
  storage; no classification code in either backend; runtime/stdlib
  functions in v0.1.0 take no struct arguments, so handwritten Assembly is
  unaffected. Register-classified struct passing is DEFERRED and, if ever
  adopted, is a new decision (it changes the ABI for those calls).
- **Non-struct aggregates:** fixed arrays are never passed/returned by
  value in v0.1.0 (no array assignment either, `TYPE_SYSTEM.md` §3.2) —
  passing an array means passing a pointer obtained by the program.

Stack-slot note (from §2.1): where the psABI assigns narrower stack slots
to some classes, Hydrolang's uniform 8-byte slot is a deliberate, defined
deviation that is self-consistent because both caller and callee are
Hydrolang-generated (or handwritten runtime/stdlib following this section).
Interop with C-compiled callers/callees is DEFERRED; claiming it requires
M0-era verification against the psABI text (P1-1).

### 2.4 Prologue/epilogue obligations (both backends)

Each backend must, per function: (1) establish the frame and 16-byte
alignment invariant of §2.1/§2.2 at every call site; (2) save every
callee-saved register it uses, restore before return; (3) on AArch64 save
`x30` in any function that calls another; (4) never fall through past the
last instruction (every path ends in `ret` of the platform ABI); (5) emit
`.section .note.GNU-stack,"",@progbits` once per emitted assembly file.
Exact instruction sequences are backend choices frozen by M5/M6 goldens.

## 3. Program entry and exit (v0.1.0, no libc) [DECIDED — HYD-DEC-003]

The runtime (not the backend) provides `_start`, the ELF entry symbol
(`RUNTIME_AND_STDLIB.md` §3): it calls `main`, then exits with `main`'s
`i32` result — x86-64: `mov edi, eax; mov eax, 60; syscall` (`exit`);
AArch64: `mov x8, 93; svc #0` with result in `x0` (exit; `x0` already holds
the result). `std.io.println(ptr, len)` uses Linux `write` (x86-64: 1;
AArch64: 64), fd 1 (`RUNTIME_AND_STDLIB.md` §2 for the full contract).
Process exit status is truncated to 8 bits by the kernel on both targets;
`main` returning 300 therefore exits with status 44 — a test case (M0/M5).

- **Stack at entry:** the Linux ELF loader hands `_start` a 16-byte-aligned
  stack pointer (x86-64: `[rsp]` = argc …; AArch64: `sp` → argc …).
  v0.1.0 `_start` ignores argc/argv/envp. Because it immediately makes a
  call, it relies on that alignment for the callee-entry invariant
  (x86-64 `rsp % 16 == 8` after `call`; AArch64 16-aligned `sp` at `bl`).
  M0 verifies loader alignment on both targets (§8 item 1); if a target
  violates it, `_start` gains an explicit align-down step by amendment.
- `_start` must never return (exit syscall is unconditional). If `main`
  were to return to it by other means that is a backend bug, not a path.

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

## 4. Data layout (generated programs)

Both targets: little-endian **[DECIDED]**, LP64 (8-byte
pointers/`long`/`usize`), primitive sizes/alignments per `TYPE_SYSTEM.md`,
struct layout per `TYPE_SYSTEM.md` §3.3 — identical on both targets for the
v0.1.0 type set (probe-verified at M8, §8 item 6). Compiler-internal layouts
are `DATA_LAYOUT.md`; the two coincide in conventions (§1.1 there) but are
separate tables for separate purposes.

## 5. Compatibility matrix

| Aspect | x86-64 SysV | AArch64 AAPCS64 | Same? |
|---|---|---|---|
| Endianness | little | little (default) | ✅ |
| Pointer size | 8 | 8 | ✅ |
| Integer arg regs | rdi rsi rdx rcx r8 r9 (stack from 7th) | x0–x7 (stack from 9th) | ❌ count/order differ |
| FP arg regs | xmm0–xmm7 | v0–v7 | ❌ names/widths differ |
| Return regs | rax / xmm0 | x0 / v0 | ❌ |
| Stack alignment at call | 16 B | 16 B | ✅ |
| Frame/link regs | rbp optional FP | x29 FP, x30 LR | ❌ design differs |
| Callee-saved set | rbx rbp r12–r15 | x19–x28, v8–v15 low | ❌ |
| Struct by value | hidden-copy arg + hidden return ptr in rdi (§2.3) | hidden-copy arg + x8 indirect result (§2.3) | ⚠️ same rule, different registers |
| Syscall mechanism/numbers | `syscall`, rax=nr | `svc #0`, x8=nr | ❌ numbers differ (write 1 vs 64; mmap 9 vs 222; munmap 11 vs 215; exit 60 vs 93) |
| Division INT_MIN/-1 | traps (`idiv` #DE) | returns INT_MIN (`sdiv`) | ❌ known divergence → UB in spec |
| Float | SSE scalar (xmm) | NEON scalar (v) | ⚠️ IEEE754 same results, different regs/instructions |
| Atomicity of misaligned accesses | may work | may fault | ❌ never rely on misaligned access |
| Object file | ELF64 | ELF64 | ✅ same format, different machine code/relocs (`readelf -h` Machine field) |

Consequences: the IR (`HYDRO_IR.md`) must be ABI-neutral (no physical
registers, no syscall numbers, no `idiv` semantics); each backend lowers
calls, frames, and syscalls independently. Cross-running requires an
emulator (`qemu-aarch64`) or real hardware — **neither was present** in the
Session 01/01.1/01.2 environments.

## 6. Symbols, relocations, linking [DECIDED — HYD-DEC-003]

- **Symbol naming:** ELF symbol = mangled Hydrolang name:
  `<module_path_joined_by_underscore>__<name>` (e.g. module `std.io`, fn
  `println` → `std_io__println`; module `main`, fn `add` → `main__add`); a
  module-level `main` function becomes plain `main` (the entry callee of
  `_start`); runtime symbols are `hydro_rt_*` plus `_start`; compiler-
  internal Assembly symbols are `hydro_<module>_<fn>`. String literals:
  `.Lhydro_str<N>` local labels in `.rodata`. Module path segments are
  lowercase identifiers, so no escaping is needed in v0.1.0. Module-private
  functions still get their mangled global symbol (unique by construction);
  localizing them is a permitted backend optimization, not a requirement.
- **Visibility:** exported functions `.globl`; string-literal labels local
  (`.L*` prefix also tells GNU as to discard them from the symbol table).
  No weak/common symbols are emitted in v0.1.0.
- **Relocations:** x86-64: direct `call <sym>` (static non-PIE → `PC32`,
  no PLT), `.quad <label>` for data pointers (`R_X86_64_64`), PC-relative
  `lea`/memory operands for `.rodata` (`R_X86_64_PC32`). AArch64:
  `bl <sym>` (`R_AARCH64_CALL26`), `adrp`+`add` page pairs for `.rodata`
  (`ADR_PREL_PG_HI21`/`ADD_ABS_LO12_NC`), `.quad <label>` (`R_AARCH64_ABS64`
  in non-PIE static links). Exact emitted forms are frozen by M5/M6 golden
  `.s` fixtures; this section fixes which relocation families are allowed.
- **Linking (exact assumption, to verify at M0):** `ld -o <out> <objects...>`
  with the default script, static non-PIE, entry `_start`. No libc, no
  dynamic loader, no `PT_INTERP`. Backends emit
  `.section .note.GNU-stack,"",@progbits` (§2.4) to avoid executable-stack
  marks. If default-script placement interferes, M0 records the minimal
  script/flags fix as a decision-log amendment. Required sections:
  `.text`, `.rodata` (string literals, read-only consts), `.data`/`.bss`
  (mutable statics — none mutable from source in v0.1.0 except runtime
  arena state in runtime objects).

## 7. Confirmed facts vs. M0 assumptions

| Statement | Status |
|---|---|
| Syscall numbers (write/mmap/munmap/exit, both arches) | **Confirmed** Session 01.1 from kernel sources (R3/R4) |
| Exit status truncated to 8 bits by kernel | Confirmed from `exit(2)` man page (R5); executed probe at M0 |
| Register lists, alignment, saved sets (§2) | SPECIFIED from psABI/AAPCS64 summaries; full-text re-verification at M0 (P1-1) |
| GNU `as` accepts the dialects/directives used | Assumption until M0 assembles them |
| Loader stack alignment at `_start` (§3) | Assumption until M0 probes it |
| Default `ld` script produces static non-PIE ELF with entry `_start` | Assumption until M0 links it |
| Relocation families emitted match §6 under GNU `as` | Assumption until M0/M5/M6 goldens |

## 8. ABI verification test plan (executed at M0/M5/M6 — not yet run)

1. M0: `_start`→exit 42 on both targets; `readelf -h` Machine/Entry checks;
   `_start` stack-alignment probe (§3).
2. Call/return: `add(40,2)` called across the ABI boundary, both targets.
3. Args > register count (7th integer arg on x86-64 stack slot; 9th on
   AArch64) and >8 float args; stack-slot order asserted by callee echo.
4. Float arg/return (`f64` in `xmm0`/`v0`; `f32` low bits).
5. Callee-saved preservation: caller sets sentinels in every callee-saved
   register, callee uses only caller-saved, caller verifies all sentinels.
6. Struct layout probe: compiled program checks size/alignment/field
   offsets for §4 structs via returned constants on both targets.
7. Exit-status truncation: `main` returns 300 → shell sees 44.
8. Stack alignment: function asserts `rsp`/AAPCS64 alignment at entry.
9. Struct by value (§2.3): 24-byte struct arg + struct return round-trip
   on both targets (hidden-copy + hidden-result paths), byte-exact.
10. Sub-64-bit extension (§2.1/§2.2): negative `i8` arg/return sign-extension
    and `u8` zero-extension asserted in the caller.

## 9. References

| # | Title / org | URL | Supports |
|---|---|---|---|
| R1 | System V ABI, AMD64 Supplement — x86-64 psABI project | https://gitlab.com/x86-psABIs/x86-64-ABI | §2.1 SysV regs/alignment/stack |
| R2 | AAPCS64 (IHI 0055) — Arm | https://developer.arm.com/documentation/ihi0055/latest/ | §2.2 AAPCS64 regs/x29/x30 |
| R3 | Linux kernel `syscall_64.tbl` — kernel.org (GitHub mirror) | https://raw.githubusercontent.com/torvalds/linux/master/arch/x86/entry/syscalls/syscall_64.tbl | §3/§5 x86-64 numbers (write 1, mmap 9, munmap 11, exit 60) — **fetched & verified Session 01.1** |
| R4 | Linux kernel `asm-generic/unistd.h` — kernel.org | https://raw.githubusercontent.com/torvalds/linux/master/include/uapi/asm-generic/unistd.h | §3/§5 AArch64 numbers (write 64, exit 93, munmap 215, mmap 222) — **fetched & verified Session 01.1** |
| R5 | Linux man-pages `exit(2)` — man7.org | https://www.man7.org/linux/man-pages/man2/exit.2.html | §3 exit semantics/truncation |

R1/R2 full-text re-verification is tracked as P1-1 (`SPECIFICATION_AUDIT.md`
§5): §2 scalar rules are stated completely enough to implement against, but
the C-interop stack-slot deviation (§2.3 note) and any missed psABI detail
are closed only by the M0 text check + §8 probes.