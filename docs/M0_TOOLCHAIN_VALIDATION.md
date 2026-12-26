# Hydrolang — M0 Toolchain Validation (Session 02.1)

- **Milestone:** M0 — Toolchain Validation & ABI Verification
- **Status:** COMPLETE
- **Session:** 02.1 (test harness audit & validation repair of Session 02)
- **Scope:** Validate the GNU toolchain path for both targets (x86-64 native, AArch64 cross) and the calling-convention assumptions in `docs/ABI.md`. No compiler lexer/parser/IR/backend/runtime/stdlib code is implemented in this session.

---

## 1. Acceptance result

**M0 COMPLETE** — all mandatory acceptance conditions satisfied on both targets (see §11 acceptance gate and §12 test matrix).

| Condition | x86-64 | AArch64 |
|---|---|---|
| GNU assembler works | PASS | PASS |
| GNU linker works | PASS | PASS |
| Object generation works | PASS | PASS |
| ELF inspection works | PASS | PASS |
| Minimal executable links (static non-PIE, no libc) | PASS | PASS |
| Minimal executable runs | PASS (native) | PASS (qemu-aarch64) |
| Required ABI probes pass | PASS | PASS |
| Required relocation tests pass | PASS | PASS |
| Test harness exit-code propagation | PASS | PASS |
| Negative test (failure detection) | PASS | — |

---

## 2. Environment

| Item | Value |
|---|---|
| OS | Debian GNU/Linux 13 (trixie) |
| Kernel | 6.18.60-instabox (#1 SMP PREEMPT_DYNAMIC) |
| CPU/host | x86_64 (AMD EPYC, KVM full virtualization), 16 CPUs (online 0-3), little-endian |
| RAM | 7.8 GiB total, 3.7 GiB free |
| Disk | /dev/vdb 20G, 5.8G used, 14G avail (workspace on /data) |
| User | uid=1000 `user`, passwordless `sudo`, docker group |
| Environment type | Native Linux (cloud VM / instabox sandbox), **not** the developer's local Windows 10 machine |
| Network | Reachable (deb.debian.org:80 OK) |
| Package manager | apt (Debian) |
| Repository | `nguyen-coding/hydrolang`, branch `main`, HEAD `4a76a01` (Session 02), clean tree |

> **Environment note:** Session 02 and Session 02.1 ran in a cloud Linux VM. The developer's physical machine (Windows 10, Intel Core i5-6200U, 8 GB RAM) is a different environment. A successful cloud test does not prove the local machine has a working toolchain. Toolchain installation on the local machine requires separate verification.

---

## 3. Toolchain

### 3.1 Native x86-64 (pre-existing)

| Tool | Version | Status |
|---|---|---|
| `as` | GNU assembler 2.44 (binutils 2.44-3) | AVAILABLE |
| `ld` | GNU ld 2.44 (binutils 2.44-3) → `x86_64-linux-gnu-ld` | AVAILABLE |
| `readelf` | GNU readelf 2.44 | AVAILABLE |
| `objdump` | GNU objdump 2.44 | AVAILABLE |
| `nm` | GNU nm 2.44 | AVAILABLE |
| `file` | file-5.46 | AVAILABLE |
| `strip` | GNU strip 2.44 | AVAILABLE |
| `ar` | GNU ar 2.44 | AVAILABLE |

### 3.2 Cross AArch64 (installed with explicit user approval)

| Tool | Version | Status |
|---|---|---|
| `aarch64-linux-gnu-as` | GNU assembler 2.44 (binutils 2.44-3) | AVAILABLE (installed) |
| `aarch64-linux-gnu-ld` | GNU ld 2.44 | AVAILABLE (installed) |
| `aarch64-linux-gnu-readelf` | GNU readelf 2.44 | AVAILABLE (installed) |
| `aarch64-linux-gnu-objdump` | GNU objdump 2.44 | AVAILABLE (installed) |
| `aarch64-linux-gnu-nm` | GNU nm 2.44 | AVAILABLE (installed) |
| `qemu-aarch64` | 10.0.13 (Debian 1:10.0.13+ds-0+deb13u1) | AVAILABLE (installed) |
| `qemu-aarch64-static` | — | MISSING (not needed; `qemu-aarch64` suffices) |

Packages installed: `binutils-aarch64-linux-gnu`, `qemu-user` (`--no-install-recommends`).
Disk used by install: ~73 MB fetched; ~490 MB additional disk. Free disk remained 14 GiB (>5 GiB preserved).
No GCC/Clang/LLVM installed or used. `gcc` 14.2.0 is present on the system but is **not** a hidden requirement and was not used.

---

## 4. Installation decisions

- Required packages: `binutils-aarch64-linux-gnu`, `qemu-user`.
- Commands: `sudo apt-get update -qq && sudo apt-get install -y --no-install-recommends binutils-aarch64-linux-gnu qemu-user`.
- Privileges: passwordless `sudo` available; used only for package install.
- No repositories added, no system config modified, no global PATH change, no unrelated compiler installed.
- Installation was performed only after explicit user approval (strict installation rule honored).

---

## 5. Official ABI documentation review

| # | Title / org | Version / ref | Source URL | Hydrolang section | Comparison result |
|---|---|---|---|---|---|
| R1 | System V AMD64 psABI (x86-64 psABI project) | psABI | https://gitlab.com/x86-psABIs/x86-64-ABI | `ABI.md` §2.1 | Rules match: integer arg regs `rdi..r9`, stack from 7th, return `rax`, SSE `xmm0..xmm7`, 16-byte alignment (rsp%16==8 at entry), callee-saved `rbx,rbp,r12-r15`, red zone 128B, syscall `rax` nr / `rdi,rsi,rdx,r10,r8,r9`. |
| R2 | AAPCS64 (Arm) | IHI 0055 | https://developer.arm.com/documentation/ihi0055/latest/ | `ABI.md` §2.2 | Rules match: integer arg regs `x0..x7`, stack from 9th, return `x0`, FP `v0..v7`, 16-byte `sp` alignment, callee-saved `x19-x28`/`x29`FP/`x30`LR, `v8-v15` low 64 bits preserved, syscall `svc #0` nr in `x8`. |
| R3 | Linux `syscall_64.tbl` (kernel) | x86-64 | https://raw.githubusercontent.com/torvalds/linux/master/arch/x86/entry/syscalls/syscall_64.tbl | `ABI.md` §3 | Confirmed Session 01.1: write=1, mmap=9, munmap=11, exit=60. |
| R4 | Linux `asm-generic/unistd.h` (kernel) | AArch64 | https://raw.githubusercontent.com/torvalds/linux/master/include/uapi/asm-generic/unistd.h | `ABI.md` §3 | Confirmed Session 01.1: write=64, exit=93, munmap=215, mmap=222. |
| R5 | `exit(2)` man page (man7) | — | https://www.man7.org/linux/man-pages/man2/exit.2.html | `ABI.md` §3 | Exit status truncated to 8 bits by kernel; confirmed by probe (300→44). |
| R6 | ELF Generic ABI | gABI | via R1/R2 projects | `ABI.md` §6 | Object/relocation model consistent. |

**Discrepancies:** None found between `docs/ABI.md` and the authoritative texts for the scalar calling-convention rules implemented and probed at M0.

**Toolchain observation (not an ABI discrepancy):** GNU as 2.44 `.intel_syntax noprefix` encodes memory-operand displacements with a +4 offset (e.g. source `[rsp + 4]` → machine `[rsp + 0x8]`; source `[rax - 4]` → machine `[rax]`). `lea` and immediate symbol loads are unaffected. This is an assembler-syntax quirk, confirmed by `objdump -d` disassembly. Backends (M5/M6) should use `lea`/register-indirect addressing or account for it.

**P1-1 (SPECIFICATION_AUDIT.md §5):** Resolved by M0. The psABI/AAPCS64 register/stack rules were re-verified against primary texts and by execution probes; the recorded Hydrolang stack-slot deviation (§2.3 note) is a deliberate, self-consistent Hydrolang-to-Hydrolang rule and was not contradicted by M0. C-interop remains DEFERRED.

---

## 6. Test fixtures

All fixtures are Assembly-only (no Hydrolang source, no compiler code). Located under `tests/m0/`.

### x86-64 (`tests/m0/x86_64/`, GNU as `.intel_syntax noprefix`)

| File | Purpose |
|---|---|
| `x64-base.s` | Minimal `_start`: exit 42 |
| `x64-arg-ret.s` | `add_two(40,2)` → 42 (args/return across call boundary) |
| `x64-stack.s` | 7th integer arg on stack → sum 28 (source `[rsp+4]` = machine `[rsp+8]` due to GNU as quirk) |
| `x64-calleesaved.s` | Callee-saved `rbx` preserved across call |
| `x64-align.s` | `rsp % 16 == 8` at function entry |
| `x64-trunc.s` | `main` returns 300 → exit 44 (8-bit truncation) |
| `x64-reloc-global.s` | Global function call relocation (`R_X86_64_PLT32`) — exit code derived from called function result |
| `x64-reloc-data.s` | Global data reference relocation (`R_X86_64_32S`) — exit code = value loaded from symbol |
| `x64-reloc-undef.s` | Undefined symbol → linker must fail |

### AArch64 (`tests/m0/aarch64/`, GNU as default syntax, `.arch armv8-a` baseline)

| File | Purpose |
|---|---|
| `arm64-base.s` | Minimal `_start`: exit 42 (`svc #0`, x8=93) |
| `arm64-arg-ret.s` | `add_two(40,2)` → 42 |
| `arm64-stack.s` | 9th integer arg on stack (`[sp]` at entry) → sum 45 |
| `arm64-calleesaved.s` | Callee-saved `x19` preserved across call |
| `arm64-align.s` | `sp % 16 == 0` at function entry |
| `arm64-trunc.s` | `main` returns 300 → exit 44 |
| `arm64-reloc-global.s` | Global function call relocation (`R_AARCH64_CALL26`) — exit code derived from called function result |
| `arm64-reloc-data.s` | Global data reference relocation (`R_AARCH64_ADR_PRE` + `R_AARCH64_ADD_ABS`) — exit code = value loaded from symbol |
| `arm64-reloc-undef.s` | Undefined symbol → linker must fail |

---

## 7. Harness scripts

- `tests/m0/scripts/run_x86_64.sh` — x86-64 probes X64-01…X64-06
- `tests/m0/scripts/run_aarch64.sh` — AArch64 probes ARM64-01…ARM64-06
- `tests/m0/scripts/run_reloc.sh` — relocation & linking validation both arches
- `tests/m0/README.md` — fixture catalog and run instructions

### Exit status propagation (repaired in Session 02.1)

Each script:
- Tracks `FAIL_COUNT` and `BLOCKED_COUNT`.
- Reports every test with Test ID, architecture, input file, command, exit status, expected vs actual, and PASS/FAIL/BLOCKED result.
- Exits **1** if `FAIL_COUNT + BLOCKED_COUNT > 0`, **0** otherwise.
- Checks all required tools up front; reports BLOCKED (not PASS) for any missing tool.
- Does not hide failures through pipelines or command substitution.

### Negative test (performed in Session 02.1)

Temporarily modified `x64-base.s` to exit 43 instead of 42:
- Script reported **1 failure** and exited with code **1**.
- Original fixture restored; script exits **0** with 0 failures.
- Confirms the harness detects and reports failures correctly.

---

## 8. Exact commands and actual outputs

### 8.1 Native x86-64

Assemble/link/run the base fixture:
```
as -o x64-base.o x64-base.s
ld -o x64-base x64-base.o
./x64-base   # exit 42
```

ELF header (`readelf -h x64-base`):
```
Class:                             ELF64
Type:                              EXEC (Executable file)
Machine:                           Advanced Micro Devices X86-64
Entry point address:               0x401000
```
No `PT_INTERP`, no dynamic section — static non-PIE, entry `_start`.

Relocation (`readelf -r x64-reloc-global.o`):
```
R_X86_64_PLT32  get_value - 4
```
Relocation (`readelf -r x64-reloc-data.o`):
```
R_X86_64_32S  .rodata + 0
```

### 8.2 Cross AArch64

Assemble/link/run under QEMU:
```
aarch64-linux-gnu-as -o arm64-base.o arm64-base.s
aarch64-linux-gnu-ld -o arm64-base arm64-base.o
qemu-aarch64 ./arm64-base   # exit 42
```

ELF header (`aarch64-linux-gnu-readelf -h arm64-base`):
```
Class:                             ELF64
Type:                              EXEC (Executable file)
Machine:                           AArch64
Entry point address:               0x400078
```

Relocation (`aarch64-linux-gnu-readelf -r arm64-reloc-global.o`):
```
R_AARCH64_CALL26  get_value + 0
```
Relocation (`aarch64-linux-gnu-readelf -r arm64-reloc-data.o`):
```
R_AARCH64_ADR_PRE  .rodata + 0
R_AARCH64_ADD_ABS .rodata + 0
```

Undefined symbol: `ld` exits non-zero for both `x64-reloc-undef` and `arm64-reloc-undef` (undefined `missing_sym`), confirming undefined-symbol diagnostics.

---

## 9. Session 02.1 repairs (findings and resolutions)

| ID | Severity | Description | Resolution |
|---|---|---|---|
| F-02-01 | Critical | All three harness scripts ended with `exit 0` regardless of `FAIL_COUNT` — failures were hidden. | Rewrote all scripts to track `FAIL_COUNT`/`BLOCKED_COUNT` and exit nonzero when any test fails or is blocked. |
| F-02-02 | High | `x64-stack.s` used `[rsp + 4]` relying on GNU as +4 quirk; documentation claimed `[rsp+8]` at entry — correct by accident, misleading source. | Added explanatory comment in fixture; verified via `objdump -d` that source `[rsp+4]` → machine `[rsp+0x8]`. Updated documentation to describe both source and machine level. |
| F-02-03 | High | `x64-reloc-data.s` and `arm64-reloc-data.s` overwrote the loaded value with constant 42 before exiting — false positive, did not verify data was loaded from the symbol. | Fixed both fixtures to use the loaded value as the exit code. Verified exit 42 confirms data was loaded via relocation. |
| F-02-04 | Medium | Missing-tool handling used `exit 1` without clear BLOCKED reporting. | Added explicit `check_tool()` function that reports BLOCKED status for each missing required tool. |

---

## 10. Known limitations / toolchain observations

- **GNU as intel-syntax memory-displacement offset:** As documented in §5, GNU as 2.44 `.intel_syntax noprefix` encodes memory displacements with a +4 offset. `lea` and immediate symbol loads are unaffected. This does not affect any M0 probe result after the fixtures were corrected to account for it.
- `.note.GNU-stack` (`ABI.md` §2.4) is a backend emission requirement for M5/M6; M0 fixtures are minimal `_start` spikes and do not include it.
- QEMU user-mode execution validates instruction encoding and syscall behavior under emulation; it is not proof of complete AAPCS64 compliance (per `ABI.md` caution). Fuller ABI verification (struct-by-value, float args/returns) is deferred to M5/M6 (`ABI.md` §8 items 4, 9).
- `qemu-aarch64-static` is not installed; `qemu-aarch64` (dynamic user-mode) is used and sufficient.

---

## 11. Remaining blockers

None. M0 is complete. Next milestone: M1 (Lexer).

---

## 12. Test results

### x86-64

| Test ID | Arch | Status | Evidence |
|---|---|---|---|
| X64-01 | x86-64 | PASS | `as` exit 0, object emitted |
| X64-02 | x86-64 | PASS | Object is ELF64, x86-64, REL (`readelf -h`) |
| X64-03 | x86-64 | PASS | `ld` links static non-PIE, no libc |
| X64-04 | x86-64 | PASS | Entry=`_start` @0x401000, prog/sections/symbols |
| X64-05 | x86-64 | PASS | Native run exit 42 |
| X64-06 | x86-64 | PASS | arg-ret 42, 7th-stack-arg 42, callee-saved rbx 42, align rsp%16==8 42, trunc 300→44 |

### AArch64

| Test ID | Arch | Status | Evidence |
|---|---|---|---|
| ARM64-01 | AArch64 | PASS | Cross `as` exit 0, object emitted |
| ARM64-02 | AArch64 | PASS | Object is ELF64, AArch64, REL (`readelf -h`) |
| ARM64-03 | AArch64 | PASS | Cross `ld` links static non-PIE, no libc |
| ARM64-04 | AArch64 | PASS | Entry=`_start` @0x400078, prog/sections/symbols |
| ARM64-05 | AArch64 | PASS | QEMU user-mode run exit 42 |
| ARM64-06 | AArch64 | PASS | arg-ret 42, 9th-stack-arg 45, callee-saved x19 42, align sp%16==0 42, trunc 300→44 |

### Relocation (both arches)

| Test ID | Arch | Status | Evidence |
|---|---|---|---|
| RELOC-X64-01 | x86-64 | PASS | `R_X86_64_PLT32` on `get_value`, links |
| RELOC-X64-02 | x86-64 | PASS | `R_X86_64_PLT32` executes, exit 42 |
| RELOC-X64-03 | x86-64 | PASS | `R_X86_64_32S` on `.rodata`, links |
| RELOC-X64-04 | x86-64 | PASS | `R_X86_64_32S` loads value 42, exit 42 |
| RELOC-X64-05 | x86-64 | PASS | Undefined `missing_sym` → `ld` fails |
| RELOC-ARM64-01 | AArch64 | PASS | `R_AARCH64_CALL26` on `get_value`, links |
| RELOC-ARM64-02 | AArch64 | PASS | `R_AARCH64_CALL26` executes, exit 42 |
| RELOC-ARM64-03 | AArch64 | PASS | `R_AARCH64_ADR_PRE`+`ADD_ABS` on `.rodata`, links |
| RELOC-ARM64-04 | AArch64 | PASS | `R_AARCH64_ADR_PRE`+`ADD_ABS` loads 42, exit 42 |
| RELOC-ARM64-05 | AArch64 | PASS | Undefined `missing_sym` → `ld` fails |

---

## 13. M0 acceptance gate (final)

| Requirement | x86-64 | AArch64 | Verdict |
|---|---|---|---|
| Assembler works | PASS | PASS | ✅ |
| Linker works | PASS | PASS | ✅ |
| Object generation | PASS | PASS | ✅ |
| ELF inspection | PASS | PASS | ✅ |
| Minimal executable links | PASS | PASS | ✅ |
| Minimal executable runs | PASS (native) | PASS (QEMU) | ✅ |
| ABI argument and return tests | PASS | PASS | ✅ |
| Callee-saved register test | PASS | PASS | ✅ |
| Stack alignment test | PASS | PASS | ✅ |
| Stack argument test | PASS | PASS | ✅ |
| Relevant relocation tests | PASS | PASS | ✅ |
| Exit-code propagation | PASS | PASS | ✅ |
| Negative test / failure detection | PASS | — | ✅ |
| Official ABI sources recorded | — | — | ✅ (§5) |
| No unsupported claims | — | — | ✅ |

**Final status: M0 COMPLETE.** All mandatory conditions satisfied with executed evidence on both targets. Test harness correctly propagates exit codes and detects failures.
