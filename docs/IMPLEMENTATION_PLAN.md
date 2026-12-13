# Hydrolang — Implementation Plan for Compiler v0.1.0 (Session 01.1 rewrite)

- **Purpose:** executable task list M0–M10; every milestone independently
  testable with measurable acceptance criteria. Do not start a milestone
  whose prerequisites fail. "Done" requires executed tests with recorded
  environment + results (`TESTING_STRATEGY.md`).
- **Status:** SPECIFIED. No milestone is started; M0 is blocked on toolchain
  installation approval (`ABI.md` §8).

## M0 — Toolchain Validation (GATE)
- **Objective:** prove GNU `as`/`ld` on both targets build and run a minimal `_start`.
- **Prerequisites:** approval to install `binutils`, `binutils-aarch64-linux-gnu`, `qemu-user` (absent Session 01/01.1).
- **Tasks:** 1) x86-64 `_start` (exit 42) assembled `.intel_syntax noprefix`, linked static non-PIE, run. 2) AArch64 equivalent (`svc`, x8=93), run under `qemu-aarch64`. 3) Calling-convention probe: `add40_2` across a call boundary both targets. 4) Record exact `as`/`ld` command lines + versions in `tests/toolchain/README.md`; amend `ABI.md` if defaults differ.
- **Files:** `platform/x86_64/linux/_start.s`, `platform/aarch64/linux/_start.s`, `tests/toolchain/run.sh`.
- **Interfaces:** none (spike); freezes dialects/flags for M5/M6.
- **Tests:** exit codes == 42 both targets; `readelf -h` Machine=`Advanced Micro Devices X86-64` / `AArch64`, Entry=`_start`; `main`->300 truncation probe == 44.
- **Acceptance:** all above pass on the recorded machine; results logged.
- **Failure cases:** assembler rejects dialect directive → record, adjust §ABI dialect decision via DECISION_LOG amendment before proceeding.
- **Risks:** sandbox stays toolchain-free (blocks everything); cross-binutils quirks.
- **Deliverable:** working spike + logged commands/versions. **Next:** M1.

## M1 — Lexer
- **Objective:** tokens per `GRAMMAR.md` §1 for the `hydro` host build.
- **Prerequisites:** M0. **Tasks:** source manager (file read, line table); token kinds enum; identifiers/keywords (frozen list); int/float/char/string literals + escapes; comments; operators; NEWLINE emission; UTF-8 validation; first-error diagnostics `file:line:col`.
- **Files:** `compiler/frontend/source.s`, `compiler/frontend/lexer.s`, `tests/lexer/`.
- **Interfaces:** `hydro_lexer_next(state*) -> Token*` (24 B layout, `ARCHITECTURE.md` §9).
- **Tests:** golden token dumps: literals (dec/hex/bin/underscore), escapes, nested-block-comment error, unterminated string/char, invalid UTF-8, keyword-vs-identifier (`and` is identifier).
- **Acceptance:** dumps byte-identical for all fixtures; error fixtures exit ≠ 0 with expected location.
- **Risks:** continuation rules are parser-level — lexer must emit raw NEWLINEs.
- **Deliverable:** lexer + fixtures. **Next:** M2.

## M2 — Parser + AST
- **Prerequisites:** M1. **Tasks:** recursive descent per EBNF (one fn per nonterminal); precedence climbing for binary ops (table `GRAMMAR.md` §3); struct literals; terminator/continuation handling (rules §1); AST arena (48 B nodes); no-recovery first-error abort.
- **Files:** `compiler/frontend/parser.s`, `compiler/frontend/ast.s`, `tests/parser/`.
- **Interfaces:** `hydro_parser_parse(tokens*) -> Module*`.
- **Tests:** AST-dump goldens for every construct; invalid: missing field in literal is M3, here: missing block, `1 and 2`, unbalanced braces, `return\n42` shape.
- **Acceptance:** goldens match; invalid fixtures rejected with location.
- **Failure cases:** ambiguity found → amend `GRAMMAR.md` + DECISION_LOG first, then code.
- **Deliverable:** parser+AST+fixtures. **Next:** M3.

## M3 — Semantic Analysis + Type Checking
- **Prerequisites:** M2. **Tasks:** symbol tables/scopes; import alias + `pub` enforcement; duplicate-definition errors; struct layout computation (offsets/size/align table shared with backends); literal ladder; exact-type checking incl. `cast` table, index type `usize`, call/return checks, immutable-`let` assignment rejection, struct-literal completeness.
- **Files:** `compiler/semantic/symtab.s`, `compiler/semantic/checker.s`, `tests/semantic/`, `tests/types/`.
- **Interfaces:** `hydro_semantic_check(ast*) -> status`; layout table exported to IR/backends.
- **Tests:** positive fixtures pass `hydro check`; negatives: `i32`→`u32` assignment, `f32` literal to `i32` var, wrong arg type, non-`pub` cross-module access, cyclic import, `return` type mismatch — each with expected `file:line:col`.
- **Acceptance:** all pos/neg fixtures match expectations.
- **Deliverable:** checker + fixtures. **Next:** M4.

## M4 — Hydro IR
- **Prerequisites:** M3. **Tasks:** type/struct tables; AST→IR lowering (blocks for if/while/short-circuit, GEP offsets from layout table); IR verifier (5 rules, `HYDRO_IR.md` §5); text dump.
- **Files:** `compiler/ir/emit.s`, `compiler/ir/verify.s`, `tests/ir/`.
- **Interfaces:** `hydro_ir_emit(ast*) -> IRModule*`, `hydro_ir_dump(mod, out*)`.
- **Tests:** IR goldens incl. `HYDRO_IR.md` §7 example; verifier negatives (hand-corrupted IR rejected).
- **Acceptance:** dumps match frozen format; verifier catches each rule violation.
- **Deliverable:** IR + fixtures. **Next:** M5.

## M5 — x86-64 Backend
- **Prerequisites:** M0, M4. **Tasks:** instruction selection (SysV); naive regalloc + spill slots; frame layout (16 B alignment, no red-zone reliance); `.intel_syntax noprefix` emission; `.rodata` literals; invokes `as`/`ld`.
- **Files:** `compiler/backend/x86_64/lower.s`, `runtime/_start_x86_64.s`, `tests/backend_x86_64/`.
- **Interfaces:** `hydro_x86_64_lower(ir*, out*) -> status`.
- **Tests:** programs exiting 42 (`add(40,2)`, loop sum, calls with 7 args, float arg), struct-offset probe; ABI plan `ABI.md` §7 items 2–5,7,8 (x86 half).
- **Acceptance:** `.s` goldens reviewed; binaries run with expected exit codes.
- **Risks:** stack-alignment bugs; regalloc spills. **Deliverable:** backend. **Next:** M6.

## M6 — AArch64 Backend
- **Prerequisites:** M5 (lessons), M0 AArch64 path. **Tasks:** AAPCS64 lowering independently; `bl`/page relocations; qemu run harness.
- **Files:** `compiler/backend/aarch64/lower.s`, `runtime/_start_aarch64.s`, `tests/backend_aarch64/`.
- **Interfaces:** `hydro_aarch64_lower(ir*, out*) -> status`. **Tests:** identical fixture corpus as M5 under `qemu-aarch64`.
- **Acceptance:** exit-code parity with M5 on every fixture. **Risks:** AAPCS64 subtleties. **Next:** M7.

## M7 — Memory Foundation
- **Prerequisites:** M5 (+M6). **Tasks:** arena allocator `runtime/alloc_<arch>.s` (mmap chunks, `alloc` null-on-fail, `free` no-op, `arena_reset`); pointer/array/struct ops end-to-end (M5/M6 backends extended: GEP patterns, LOAD/STORE widths per type); zero-fill example in `std.mem` DEFERRED unless free.
- **Files:** `runtime/alloc_x86_64.s`, `runtime/alloc_aarch64.s`, backend patches, `tests/memory/`, `examples/pointers.hyd`.
- **Tests:** malloc-casted struct field writes read back; arena growth past 64 KiB; `alloc` failure path (huge request → null checked); layout probes both targets; double-`free` no-op under arena.
- **Acceptance:** all pass both targets; semantics match `MEMORY_MODEL.md` §4.2 examples.
- **Risks:** mmap arg registers per arch (6 args both — verify), chunk bookkeeping bugs.

## M8 — Core Standard Library
- **Prerequisites:** M7. **Tasks:** `std/io_<arch>.s` (`println` via write syscall + `'\n'`, partial-write loop); link-on-import rule in driver; integer-formatting DEFERRED decision recorded first if attempted.
- **Files:** `std/io_x86_64.s`, `std/io_aarch64.s`, `tests/stdlib/`, `examples/hello.hyd`.
- **Interfaces:** `std_io__println(ptr, len)` per `RUNTIME_AND_STDLIB.md` §2.
- **Tests:** hello-world stdout byte-exact (`Hello, Hydrolang!\n`); no-import program contains no io code (`nm` check); long string > pipe buffer partial writes.
- **Acceptance:** above pass both targets. **Next:** M9.

## M9 — Compiler CLI
- **Prerequisites:** M8. **Tasks:** subcommands `build/run/check/version/help` (`LANGUAGE_SPEC.md` §6); `hydro.toml` subset parser (hand-written, unknown-key = error); target/output flags; run = build + fork/exec/wait child, propagate exit status; temp-file cleanup.
- **Files:** `compiler/driver/main.s`, `compiler/driver/config.s`, `tests/cli/`.
- **Tests:** each subcommand happy+error paths; wrong target/flag → usage+exit≠0; `hydro run` returns child's 42; build via `hydro.toml` and via single file.
- **Acceptance:** CLI surface exactly as specified; only implemented commands documented. **Next:** M10.

## M10 — Integration and Release
- **Prerequisites:** M9. **Tasks:** full corpus both targets in CI-style script; reproducible-build check (two builds byte-identical, recorded); docs accuracy pass (remove SPECIFIED→IMPLEMENTED upgrades only with evidence); benchmark baselines recorded per `BENCHMARK_STRATEGY.md` (no claims without data); release packaging notes.
- **Files:** `tests/run_all.sh`, `docs/` amendments, release notes.
- **Acceptance:** M0–M9 suites green on recorded envs; `hydro 0.1.0-alpha` report issued honestly per category.
- **Failure cases:** any red suite blocks release; document as known issue.

## 6. Benchmarks
Protocol in `BENCHMARK_STRATEGY.md` (supersedes former §6 here).

## 7. First coding task (Session 02)
**Session 02 — M0 Toolchain Validation**, exactly as M0 above, beginning with
read-only environment diagnostics. Rationale: all production code is Assembly;
nothing can be assembled until one proven toolchain path exists per target.

## 8. Definition of done
Specs-first fixes; executed tests with recorded env/results; golden changes
reviewed; status labels upgraded only with evidence (`DECISION_LOG.md`).
