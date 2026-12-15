# Hydrolang — Testing and Verification Strategy (Session 01.2 revision)

- **Purpose:** how every milestone proves correctness; no result is claimed
  unless executed and recorded.
- **Status:** SPECIFIED (Sessions 01.1–01.2). Suites are created with their
  milestones. No suite exists yet.
- **Verification vocabulary:** a fixture is *observable* only with: input,
  expected stdout bytes / exit code / diagnostic `file:line:col`, and the
  exact command. Line/col expectations are 1-based scalar columns
  (`DATA_LAYOUT.md` §3).

## 1. Rules

- Every feature ships with: a valid example, an invalid example (where the
  language can reject it), expected output/diagnostic, and a reproducible
  command. Golden files change only via reviewed diffs.
- Test output records: machine, OS, toolchain versions (`as --version`,
  `ld --version`, `qemu-aarch64 --version`), target, date. "Passed" without that record does not exist.
- UB cases (`MEMORY_MODEL.md`) are documented, not asserted as pass/fail
  where hardware behavior legitimately varies (e.g. div-by-zero on x86-64
  traps vs AArch64 wraps — asserted only as "divergent UB" notes).
- Cross-architecture parity means: the **same** `.hyd` fixture corpus run
  on both targets must produce identical stdout and exit codes (assembly
  text differs and is golden-tested per-arch separately). Divergences are
  spec-listed UB only (`ABI.md` §5); any other parity break blocks M6/M10.

## 2. Categories → location → milestone

| # | Category | Location | Milestone | Observable result |
|---|---|---|---|---|
| 1 | Lexer unit (token dumps) | `tests/lexer/` | M1 | token dump bytes (kind:text per §5.1); layout assertions (`DATA_LAYOUT.md` §9) |
| 2 | Parser unit (AST dumps) | `tests/parser/` | M2 | AST dump bytes for every construct |
| 3 | Grammar acceptance/invalid | `tests/grammar/` | M2 | accept/reject per `GRAMMAR.md` §8 incl. N1–N20 |
| 4 | Type-checking pos/neg | `tests/types/` | M3 | `hydro check` exit code + diagnostic location |
| 5 | Semantic (scopes/imports/pub/consts) | `tests/semantic/` | M3 | exit code + diagnostic location |
| 6 | IR goldens + verifier negatives | `tests/ir/` | M4 | dump bytes; verifier accept/reject per `HYDRO_IR.md` §7 V1–V18 |
| 7 | Backend `.s` goldens + run/exit-code | `tests/backend_x86_64/`, `tests/backend_aarch64/` | M5, M6 | golden `.s` bytes (reviewed diffs); exit codes |
| 8 | ABI (`ABI.md` §8 items 1–10) | `tests/abi/` | M0, M5, M6 | probe exit codes / echoed values |
| 9 | Memory/allocator | `tests/memory/` | M7 | §7.1 T1–T9 of `MEMORY_MODEL.md` |
| 10 | Runtime/stdlib (println contract) | `tests/stdlib/` | M8 | byte-exact stdout; `nm` link-on-use absence/presence |
| 11 | Integration / end-to-end | `tests/e2e/` | M8–M10 | hello-world + programs via full pipeline, both targets |
| 12 | Cross-architecture parity | shared fixture corpus | M6, M10 | identical stdout+exit on both targets |
| 13 | CLI/`hydro.toml` | `tests/cli/` | M9 | subcommand exit codes, output-file presence/absence |
| 14 | Regression | per-category dirs | ongoing | every fixed bug adds a fixture that fails pre-fix |

## 3. Running

- Host = target: run binary directly, assert exit code/stdout.
- Host ≠ target (AArch64 on x86-64): run under `qemu-aarch64` (v0.1.0 static
  binaries need no `-L` sysroot). Same assertions.
- Harness: shell scripts only (`tests/run_all.sh` at M10); each suite prints
  PASS/FAIL per fixture and exits non-zero on any FAIL. No test may depend
  on network, wall-clock timing (benchmarks separate), or absolute paths.
- A suite that cannot run in the current environment (e.g. no qemu) reports
  **BLOCKED**, never PASS. Environment blocks are recorded with results.

## 4. Promotion rules

A milestone's acceptance criteria (`IMPLEMENTATION_PLAN.md`) must pass in a
recorded environment; status labels in docs move SPECIFIED → IMPLEMENTED →
VERIFIED only then. A failing fixture blocks its milestone; waivers are
decision-log entries with expiry, never silent skips.

## 5. Traceability

Every requirement (REQ-01…18) maps to at least one category above;
`SPECIFICATION_AUDIT.md` holds the table. A requirement with no executable
test at its milestone is UNVERIFIED by definition, whatever its spec status.