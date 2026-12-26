# Hydrolang M0 Toolchain Validation Tests

This directory holds the isolated Assembly-only test fixtures for milestone M0
(Toolchain Validation & ABI Verification). No Hydrolang language features are
implemented here — these fixtures validate the GNU toolchain path on both
targets before any compiler code is written.

## Structure

- `x86_64/`   Native x86-64 (System V AMD64) probes (GNU as `.intel_syntax noprefix`)
- `aarch64/`  Cross AArch64 (AAPCS64) probes, executed under QEMU user-mode
- `scripts/`  Shell orchestration harnesses (build/test tooling only)
- `README.md` this file

## Test IDs

| Test ID | Meaning | Arch |
|---|---|---|
| X64-01 | Assembler availability + object emission | x86-64 |
| X64-02 | Object format (ELF64/x86-64/REL) | x86-64 |
| X64-03 | Linker (static non-PIE, no libc) | x86-64 |
| X64-04 | Executable inspection (header/entry/sections/symbols) | x86-64 |
| X64-05 | Native execution (exit 42) | x86-64 |
| X64-06 | ABI probes: arg-ret / 7th-stack-arg / callee-saved / alignment / truncation | x86-64 |
| X64-07 | Stack-argument location (disassembly: callee reads `[rsp+0x8]`) | x86-64 |
| ARM64-01 | Cross-assembler availability + object emission | AArch64 |
| ARM64-02 | Object format (ELF64/AArch64/REL) | AArch64 |
| ARM64-03 | Cross-linker (static non-PIE, no libc) | AArch64 |
| ARM64-04 | Executable inspection | AArch64 |
| ARM64-05 | QEMU execution (exit 42) | AArch64 |
| ARM64-06 | ABI probes: arg-ret / 9th-stack-arg / callee-saved / alignment / truncation | AArch64 |
| ARM64-07 | Stack-argument location (disassembly: callee loads `[sp]`) | AArch64 |
| RELOC-X64-01/02 | Global function-call relocation (`R_X86_64_PLT32`) + execution | x86-64 |
| RELOC-X64-03/04 | Global data-reference relocation (`R_X86_64_32S`) + loaded value | x86-64 |
| RELOC-X64-05 | Undefined symbol → linker failure, diagnostic names symbol | x86-64 |
| RELOC-ARM64-01/02 | Global function-call relocation (`R_AARCH64_CALL26`) + execution | AArch64 |
| RELOC-ARM64-03/04 | Global data-reference relocation (`R_AARCH64_ADR_PREL_PG_HI21` + `R_AARCH64_ADD_ABS_LO12_NC`) + loaded value | AArch64 |
| RELOC-ARM64-05 | Undefined symbol → linker failure, diagnostic names symbol | AArch64 |

## Running

All scripts are portable: they resolve the repository root from their own
location, use an isolated temporary output directory (cleaned on exit), never
modify the source fixtures, and work from any working directory.

Central entrypoint (runs every mandatory suite in order):
```
tests/m0/scripts/run_all.sh
```

Individual suites:
```
tests/m0/scripts/run_x86_64.sh   # native x86-64
tests/m0/scripts/run_aarch64.sh  # cross AArch64 + QEMU
tests/m0/scripts/run_reloc.sh    # relocation & linking (both arches)
```

Negative / adversarial validation (proves the harness detects failures):
```
tests/m0/scripts/negative_tests.sh
```

Each script prints one PASS/FAIL/BLOCKED block per test with Test ID,
architecture, input file, command, exit status, expected vs actual result.
A suite exits nonzero if any mandatory test FAILs or is BLOCKED.

## Reproducibility

All build outputs live in an isolated temp dir; source fixtures are never
modified and no stale artifacts are reused. Running `run_all.sh` twice in
succession produces equivalent results.

## Scope note

These fixtures validate toolchain + ABI assumptions only. They do not, and do
not claim to, implement the Hydrolang lexer, parser, IR, backends, runtime, or
stdlib. Per `ABI.md` §8, fuller ABI verification (struct-by-value, float args,
etc.) is deferred to M5/M6. M0 is valid for the cloud Linux validation
environment in which it was executed; it is not transferable to the
developer's local Windows 10 machine (no toolchain installed there).
