# Hydrolang M0 Toolchain Validation Tests

This directory holds the isolated Assembly-only test fixtures for milestone M0
(Toolchain Validation & ABI Verification). No Hydrolang language features are
implemented here — these fixtures validate the GNU toolchain path on both
targets before any compiler code is written.

## Structure

- `x86_64/`   Native x86-64 (System V AMD64) probes
- `aarch64/`  Cross AArch64 (AAPCS64) probes, executed under QEMU user-mode
- `scripts/`  Shell orchestration harnesses (build/test tooling only)
- `README.md` this file

## Test IDs

| Test ID | Meaning | Arch |
|---|---|---|
| X64-01 | Assembler availability | x86-64 |
| X64-02 | Object format (ELF64/x86-64/REL) | x86-64 |
| X64-03 | Linker (static non-PIE, no libc) | x86-64 |
| X64-04 | Executable inspection (header/entry/sections/symbols) | x86-64 |
| X64-05 | Native execution (exit 42) | x86-64 |
| X64-06 | ABI probes (args/return/callee-saved/alignment/stack/truncation) | x86-64 |
| ARM64-01 | Cross-assembler availability | AArch64 |
| ARM64-02 | Object format (ELF64/AArch64/REL) | AArch64 |
| ARM64-03 | Cross-linker (static non-PIE, no libc) | AArch64 |
| ARM64-04 | Executable inspection | AArch64 |
| ARM64-05 | QEMU execution (exit 42) | AArch64 |
| ARM64-06 | ABI probes (args/return/callee-saved/alignment/stack/truncation) | AArch64 |

## Running

Native x86-64 (requires `as`/`ld`/`readelf`):
```
tests/m0/scripts/run_x86_64.sh
```

AArch64 cross (requires `aarch64-linux-gnu-as/ld` + `qemu-aarch64`):
```
tests/m0/scripts/run_aarch64.sh
```

Each script prints one `PASS`/`FAIL` block per test with Test ID, architecture,
input file, command, exit status, expected vs actual result. A non-zero exit
from any command is reported as FAIL — failures are never hidden.

## Scope note

These fixtures validate toolchain + ABI assumptions only. They do not, and do
not claim to, implement the Hydrolang lexer, parser, IR, backends, runtime, or
stdlib. Per `ABI.md` §8, fuller ABI verification (struct-by-value, float args,
etc.) is deferred to M5/M6.
