# Hydrolang — Testing and Verification Strategy

- **Purpose:** how every milestone proves correctness; no result is claimed
  unless executed and recorded.
- **Status:** SPECIFIED (Session 01.1). Suites are created with their milestones.

## 1. Rules

- Every feature ships with: a valid example, an invalid example (where the
  language can reject it), expected output/diagnostic, and a reproducible
  command. Golden files change only via reviewed diffs.
- Test output records: machine, OS, toolchain versions (`as --version`
  etc.), target, date. "Passed" without that record does not exist.
- UB cases (`MEMORY_MODEL.md`) are documented, not asserted as pass/fail
  where hardware behavior legitimately varies (e.g. div-by-zero on x86-64
  traps vs AArch64 wraps — asserted only as "divergent UB" notes).

## 2. Categories → location → milestone

| # | Category | Location | Milestone |
|---|---|---|---|
| 1 | Lexer unit (token dumps) | `tests/lexer/` | M1 |
| 2 | Parser unit (AST dumps) | `tests/parser/` | M2 |
| 3 | Grammar acceptance/invalid | `tests/grammar/` | M2 |
| 4 | Type-checking pos/neg | `tests/types/`, `tests/semantic/` | M3 |
| 5 | Semantic (scopes/imports/pub) | `tests/semantic/` | M3 |
| 6 | IR goldens + verifier negatives | `tests/ir/` | M4 |
| 7 | Backend `.s` goldens + run/exit-code | `tests/backend_x86_64/`, `tests/backend_aarch64/` | M5, M6 |
| 8 | ABI (`ABI.md` §7 items) | `tests/abi/` | M5, M6 |
| 9 | Memory/allocator | `tests/memory/` | M7 |
| 10 | Native executable (hello, exit codes) | `tests/e2e/` | M8–M10 |
| 11 | Cross-architecture parity | shared fixture corpus, both targets | M6, M10 |
| 12 | CLI/`hydro.toml` | `tests/cli/` | M9 |
| 13 | Regression (every fixed bug gets a fixture) | per-category dirs | ongoing |

## 3. Running

- Host = target: run binary directly, assert exit code/stdout.
- Host ≠ target (AArch64 on x86-64): run under `qemu-aarch64` (+ `-L`
  sysroot only if a sysroot-linked binary is ever produced; v0.1.0 static
  binaries need none). Same assertions.
- Harness: shell scripts only (`tests/run_all.sh` at M10); each suite prints
  PASS/FAIL per fixture and exits non-zero on any FAIL. No test may depend
  on network, wall-clock timing (benchmarks separate), or absolute paths.

## 4. Promotion rules

A milestone's acceptance criteria (`IMPLEMENTATION_PLAN.md`) must pass in a
recorded environment; status labels in docs move SPECIFIED → IMPLEMENTED →
VERIFIED only then. A failing fixture blocks its milestone; waivers are
decision-log entries with expiry, never silent skips.
