# Hydrolang — Implementation Plan for Compiler v0.1.0

Target: `hydro` compiling `.hyd` sources to native Linux ELF executables for
x86-64 and AArch64, feature set per `PRD.md` §4.1. Every milestone is
independently testable; do not start a milestone whose dependency gate fails.
No milestone is "done" without its tests executed and outputs recorded.

## Milestones

### M0 — Toolchain validation spike (GATE for everything) 🚧 BLOCKED in Session 01 sandbox
- **Objective:** prove GNU `as` + `ld` (both targets) assemble/link/run a
  minimal `_start` that exits with code 42.
- **Dependencies:** approval to install `binutils`, `binutils-aarch64-linux-gnu`,
  `qemu-user` (none present in the Session 01 sandbox — see final report §A).
- **Files:** `platform/x86_64/linux/_start.s`, `platform/aarch64/linux/_start.s`,
  `tests/toolchain/run.sh` (shell orchestration only).
- **Interfaces:** none (spike); establishes the exact assembler dialects/invocations.
- **Acceptance:** `x86_64: ./prog; echo $?` → `42`; AArch64 binary runs under
  `qemu-aarch64` → `42`; `readelf -h` shows correct `Machine` per target.
- **Tests:** exit codes above; `readelf` header assertions.
- **Risks:** sandbox may remain toolchain-free → all later milestones blocked;
  cross-binutils quirks.

### M1 — Lexer
- **Objective:** tokenize `.hyd` per `GRAMMAR.md` §1 (incl. NEWLINE terminator).
- **Dependencies:** M0.
- **Files:** `compiler/frontend/lexer.s`, token-kind constants in header comments.
- **Interfaces:** `hydro_lexer_next(state*) -> token*` (§ARCHITECTURE symbols);
  `Token { kind, text_ptr, text_len, loc }` layout fixed in the file header.
- **Acceptance:** golden token dumps for fixtures (keywords, literals, comments,
  unterminated string/char errors with locations).
- **Tests:** `tests/lexer/` fixtures compared byte-for-byte; error cases exit ≠ 0.
- **Risks:** newline-token rules vs line continuation (`GRAMMAR.md` §3).

### M2 — Parser + AST
- **Objective:** recursive-descent parse to AST per `GRAMMAR.md` §2.
- **Dependencies:** M1. Open spec items: struct literals, `and/or/not` spelling.
- **Files:** `compiler/frontend/parser.s`, `compiler/frontend/ast.s`.
- **Interfaces:** `hydro_parser_parse(token_stream*) -> ast_module*`.
- **Acceptance:** AST text dumps match golden files for all §4.1 constructs.
- **Tests:** `tests/parser/` golden dumps + syntax-error fixtures.
- **Risks:** grammar ambiguities discovered here — fix `GRAMMAR.md` first, then code.

### M3 — Semantic analysis + type checker
- **Objective:** scopes, imports/exports, exact-type checking (`TYPE_SYSTEM.md`).
- **Dependencies:** M2; literal-typing ladder and cast rules frozen beforehand.
- **Files:** `compiler/semantic/symtab.s`, `compiler/semantic/checker.s`.
- **Interfaces:** `hydro_semantic_check(ast*) -> status`.
- **Acceptance:** valid programs pass; each invalid fixture fails with the
  expected `file:line:col` diagnostic.
- **Tests:** `tests/semantic/` positive/negative fixtures.
- **Risks:** spec holes (§8 of `LANGUAGE_SPEC.md`) — resolve in docs, not code.

### M4 — Hydro IR emission
- **Objective:** checked AST → Hydro IR (`ARCHITECTURE.md` §3), text dump.
- **Dependencies:** M3. **Files:** `compiler/ir/emit.s`.
- **Interfaces:** `hydro_ir_emit(checked_ast*) -> ir_module*`.
- **Acceptance:** IR dumps for fixtures match golden files; verifier-less
  sanity: every block ends with a terminator.
- **Tests:** `tests/ir/` golden dumps.
- **Risks:** IR design churn — freeze §3 before coding.

### M5 — x86-64 backend
- **Objective:** IR → GNU-as x86-64 for: constants, arithmetic, calls,
  `if`/`while`, locals. `main -> i32` exit works end-to-end.
- **Dependencies:** M0, M4. **Files:** `compiler/backend/x86_64/lower.s`,
  extends `runtime/` `_start`.
- **Interfaces:** `hydro_x86_64_lower(ir_module*, out_buf*) -> status`.
- **Acceptance:** fixture programs assemble, link, exit with expected codes
  (e.g. `return 40 + 2` → exit 42).
- **Tests:** `tests/backend_x86_64/` run-and-check-exit-code; `readelf` sanity.
- **Risks:** register allocation naivety; SysV stack alignment bugs.

### M6 — AArch64 backend
- **Objective:** parity with M5 for AArch64 (independent implementation).
- **Dependencies:** M5 lessons, M0 AArch64 path. **Files:** `compiler/backend/aarch64/lower.s`.
- **Interfaces:** `hydro_aarch64_lower(ir_module*, out_buf*) -> status`.
- **Acceptance:** same fixtures pass under `qemu-aarch64`; exit codes match M5.
- **Tests:** `tests/backend_aarch64/` (shared fixture corpus with M5).
- **Risks:** AAPCS64 subtleties; no native hardware in sandbox.

### M7 — Native executable end-to-end + `std.io`
- **Objective:** `hydro hello.hyd -o hello` runs and prints
  `Hello, Hydrolang!`; driver CLI complete for the two targets.
- **Dependencies:** M5 (+M6 for ARM). **Files:** `compiler/driver/main.s`,
  `runtime/` write/exit, `std/io.s` (Assembly builtin, per-arch).
- **Interfaces:** CLI: `hydro <input.hyd> -o <output> [--target x86_64-linux|aarch64-linux]`.
- **Acceptance:** stdout byte-exact; wrong target/unknown flag exits ≠ 0 with usage.
- **Tests:** `tests/e2e/` hello + error-path fixtures.
- **Risks:** syscall/`.rodata` string layout bugs.

### M8 — Memory model basics
- **Objective:** pointers (`&`, `*`), arrays, structs (layout per
  `TYPE_SYSTEM.md`), static memory, `alloc`/`free` runtime (mechanism per ADR).
- **Dependencies:** M7; provenance + allocator decisions closed.
- **Files:** backend extensions, `runtime/alloc.s`, `examples/` pointer/array demos.
- **Acceptance:** struct/array/pointer fixtures produce expected exit codes/output
  on both targets; layout assertions via compiled probes (offset prints).
- **Tests:** `tests/memory/` both-target runs.
- **Risks:** the largest ABI-adjacent risk; layout divergence between backends.

### M9 — Core libraries, examples, benchmark harness
- **Objective:** minimal `std/` beyond `io`, `examples/hello.hyd`,
  benchmark script + baselines (§6). Optimizer remains pass-through.
- **Dependencies:** M8. **Files:** `std/`, `examples/`, `tests/bench/`.
- **Acceptance:** benchmarks run and record (not necessarily "win") metrics;
  no performance claim without the §6 protocol.
- **Risks:** premature optimization — forbidden before correctness (§6).

Future (post-v0.1.0): dataflow/reactive constructs, generics, `Result<T>`,
SSA/optimizer passes, additional OS targets.

## 6. Benchmark framework (protocol, no data yet)

Metrics: `hydro` binary size; generated executable size; peak RSS
(`/usr/bin/time -v` where available); startup, compile, and execution time;
allocation count (runtime counter); runtime dependencies (`ldd` output —
expected "not a dynamic executable" for v0.1.0). Comparators: equivalent
algorithms in C (compiled, e.g. `-O2`) and Rust/Go **if** sandboxes provide
them — if a comparator toolchain is absent, record "not measured" rather
than estimating. Same machine, same inputs, ≥5 runs, report median.
Publication rule: no Hydrolang performance claim without this data attached.

## 7. First coding task (Session 02 entry)

**M0 toolchain spike, x86-64 first, then AArch64** — files, interfaces,
tests, and acceptance exactly as in M0 above. Only after M0 passes does M1
(lexer, x86_64 host build of `hydro`) begin. Rationale: every later module
is Assembly and cannot even be assembled until one assembler/linker path is
proven on both architectures; the Session 01 sandbox has none installed.

## 8. Definition of done (all milestones)

Code reviewed against `docs/` specs; tests executed in a named environment
(never claim unrun results); golden files updated only with reviewed diffs;
spec deviations fixed in specs first (or recorded as ADRs).
