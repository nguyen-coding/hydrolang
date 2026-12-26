# Hydrolang — Implementation Plan for Compiler v0.1.0 (Session 01.2 revision)

- **Purpose:** executable task list M0–M10; every milestone independently
  testable with measurable acceptance criteria. Do not start a milestone
  whose prerequisites fail. "Done" requires executed tests with recorded
  environment + results (`TESTING_STRATEGY.md`).
- **Status:** SPECIFIED. M0 (Toolchain Validation) is COMPLETE per Session 02; all other milestones are not started. M1 requires the frozen grammar + token layout and the now-passing M0 gate.
- **Dependency rule (Session 01.2):** M1 requires the frozen grammar + token
  layout (`GRAMMAR.md`, `DATA_LAYOUT.md` §5); M2 requires M1; M3 requires
  the AST + type contracts (`DATA_LAYOUT.md` §6, `TYPE_SYSTEM.md`); M4
  requires M3; M5/M6 require M4 **and** the ABI/IR specifications of
  `ABI.md` §2 + `HYDRO_IR.md` (SPECIFIED at 01.2; VERIFIED only when M0
  runs); M7 requires working M5/M6 backend support for LOAD/STORE/GEP/
  ALLOCA (the memory instruction set is implemented by the backends at
  M5/M6 — M7 adds the allocator runtime and its semantics tests); M8
  requires M7 (runtime + memory contracts); M9 requires M1–M8 pipeline;
  M10 requires executed M0–M9 suites, never documentation alone.

Each milestone lists: Objective · Prerequisites · Tasks · Files ·
Interfaces · Dependencies · Positive tests · Negative tests · Acceptance ·
Failure cases · Risks · Deliverables · Next.

## M0 — Toolchain Validation (GATE)
- **Objective:** prove GNU `as`/`ld` on both targets build and run a minimal `_start`.
- **Prerequisites:** approval to install `binutils`, `binutils-aarch64-linux-gnu`, `qemu-user` (absent in Sessions 01/01.1/01.2 environments).
- **Tasks:** 1) x86-64 `_start` (exit 42) assembled `.intel_syntax noprefix`, linked static non-PIE, run; probe loader stack alignment (`ABI.md` §3). 2) AArch64 equivalent (`svc`, x8=93), run under `qemu-aarch64`. 3) Calling-convention probe: `add40_2` across a call boundary; callee-saved sentinels; 7th/9th-arg stack slots (`ABI.md` §8 items 2,3,5). 4) Exit-truncation probe (300 → 44). 5) Record exact `as`/`ld` command lines + versions in `tests/m0/README.md` and `docs/M0_TOOLCHAIN_VALIDATION.md` §3/§8; amend `ABI.md` §7 assumptions that fail, via DECISION_LOG entry.
- **Files:** `tests/m0/scripts/run_all.sh` (central entrypoint), `tests/m0/scripts/run_x86_64.sh`, `tests/m0/scripts/run_aarch64.sh`, `tests/m0/scripts/run_reloc.sh`, `tests/m0/scripts/negative_tests.sh`, `tests/m0/README.md`, `docs/M0_TOOLCHAIN_VALIDATION.md`.
- **Interfaces:** none (spike); freezes dialects/flags/relocation forms for M5/M6.
- **Dependencies:** external toolchain approval only.
- **Positive tests:** exit codes == 42 both targets; `readelf -h` Machine=`Advanced Micro Devices X86-64` / `AArch64`, Entry=`_start`; truncation probe == 44; alignment probe passes.
- **Negative tests:** wrong syscall number / dialect directive / wrong exit code / assembler failure / linker failure / missing tool / missing relocation record / incorrect relocation type / wrong undefined-symbol diagnostic — each recorded as FAIL or BLOCKED, proving the harness can fail (see `tests/m0/scripts/negative_tests.sh`).
- **Acceptance:** all probes pass on the recorded machine; results logged with versions. **M0 COMPLETE (Session 02):** x86-64 and AArch64 assembler/linker/ELF inspection/execution/ABI probes all PASS; relocation & linking validated; recorded in `docs/M0_TOOLCHAIN_VALIDATION.md` and `tests/m0/`.
- **Completion:** M0 gate passed on 2026-12-26 (Session 02.2 closure); environment Debian 13 / binutils 2.44 (native x86-64) + binutils-aarch64-linux-gnu 2.44 + qemu-aarch64 10.0.13 (cross). No corrections to `ABI.md` required. All evidence in `docs/M0_TOOLCHAIN_VALIDATION.md` and `tests/m0/`. Result valid for the cloud Linux validation environment only — not transferable to the developer's Windows 10 machine (no toolchain installed there). **Next:** M1.

## M1 — Lexer
- **Objective:** tokens per `GRAMMAR.md` §1 for the `hydro` host build.
- **Prerequisites:** M0 passed; grammar + `Token`/`LexerState` layouts frozen (01.2).
- **Tasks:** source manager (file read, line table); UTF-8 validation pass; token kinds enum (`DATA_LAYOUT.md` §5.1); identifiers/keywords/reserved type names; int/float/char/string literals + escapes + underscore rules; comments; operators (maximal munch); NEWLINE emission **with §1.2 suppression applied in the lexer** (bracket depth, prev/next-significant rules); first-error diagnostics `file:line:col`.
- **Files:** `compiler/frontend/source.s`, `compiler/frontend/lexer.s`, `tests/lexer/`.
- **Interfaces:** `hydro_lexer_next(state*) -> Token*` (32 B, `DATA_LAYOUT.md` §5), `hydro_lexer_peek(state, k)` (k ≤ 1), `LexerState` 48 B (§7.1).
- **Dependencies:** M0; `GRAMMAR.md` §1, `DATA_LAYOUT.md` §3–§5.
- **Positive tests:** golden token dumps: literals (dec/hex/bin/underscore), escapes, keywords vs identifiers (`and` is identifier), newline-suppression cases N2–N6 (`GRAMMAR.md` §8), CRLF handling, text-slice invariant (`DATA_LAYOUT.md` §9 item 2), layout assertions (§9 item 1).
- **Negative tests:** nested-block-comment error (unterminated), unterminated string/char, invalid UTF-8 byte, invalid escape, bad underscore placement, `0b102`, lone `|`, non-ASCII char literal — each exit ≠ 0 with expected location.
- **Acceptance:** dumps byte-identical for all fixtures; error fixtures exit ≠ 0 with expected `file:line:col`.
- **Failure cases:** a fixture contradicts `GRAMMAR.md` §1 → fix spec by decision entry first, then lexer.
- **Risks:** suppression rule 2 (next-significant) edge cases with comments between newline and `.`.
- **Deliverables:** lexer + fixtures. **Next:** M2.

## M2 — Parser + AST
- **Objective:** AST per `DATA_LAYOUT.md` §6 for every grammatical construct.
- **Prerequisites:** M1.
- **Tasks:** recursive descent per `GRAMMAR.md` §2/§7 (one function per nonterminal, iterative precedence levels, statement dispatch, 2-token lookahead only for struct literals); terminator handling (§3: required/optional cases, skip before `else`); struct-literal condition suppression flag (§3.4); assignable predicate (§4); AST arena (64 B linked-tree nodes); no-recovery first-error abort.
- **Files:** `compiler/frontend/parser.s`, `compiler/frontend/ast.s`, `tests/parser/`, `tests/grammar/`.
- **Interfaces:** `hydro_parser_parse(lexer_state*) -> Node*` (ND_MODULE root); ParserState is frontend-private abstract (`DATA_LAYOUT.md` §7.10).
- **Dependencies:** M1; `GRAMMAR.md` §2–§7.
- **Positive tests:** AST-dump goldens for every construct (§8 valid corpus, N1–N20 shapes, nested expressions/blocks, struct literals, pointer types, multiline via continuation).
- **Negative tests:** `1 and 2`, missing block (`fn g() -> i32 = 42`), unbalanced braces/parens, `x += 1`, trailing commas, reserved type name as binding, `return`-newline shape N1 (parse-accept + recorded shape), invalid assignment target `a + b = 1`.
- **Acceptance:** goldens match; invalid fixtures rejected with location; left-recursion audit table (§7) holds in code (no production needs >2 lookahead — asserted by peek-counter test hook if implemented).
- **Failure cases:** ambiguity found → amend `GRAMMAR.md` + DECISION_LOG first, then code.
- **Risks:** condition suppression flag leaking into nested contexts (mitigated by N11 fixture + re-enable delimiters).
- **Deliverables:** parser+AST+fixtures. **Next:** M3.

## M3 — Semantic Analysis + Type Checking
- **Objective:** name resolution, scopes, imports/exports, exact typing, struct layout, module-constant evaluation.
- **Prerequisites:** M2; AST (`DATA_LAYOUT.md` §6) and `TYPE_SYSTEM.md` contracts frozen.
- **Tasks:** symbol tables/scopes (`Symbol` 56 B, `Scope` 32 B); import alias + `pub` enforcement (incl. import-qualified call resolution shape, `GRAMMAR.md` §5); duplicate-definition errors; module-name uniqueness (file stems); interned `TypeDesc` table + struct layout computation (offsets/size/align shared to IR/backends); literal ladder; exact-type checking incl. `cast` table, index type `usize`, call/return checks, immutable-`let` **and parameter** assignment rejection, struct-literal completeness, empty-struct/zero-array rejection, `void` misuse rejection; compile-time constant evaluation for module `let`.
- **Files:** `compiler/semantic/symtab.s`, `compiler/semantic/checker.s`, `compiler/semantic/layout.s`, `tests/semantic/`, `tests/types/`.
- **Interfaces:** `hydro_semantic_check(ast*) -> status`; exports type table + struct table (layouts `DATA_LAYOUT.md` §7.5–7.6) to IR/backends.
- **Dependencies:** M2.
- **Positive tests:** fixtures pass `hydro check` (valid corpus incl. const evaluation results asserted via downstream IR constants at M4).
- **Negative tests:** `i32`→`u32` assignment, float literal to `i32` var, wrong arg type, non-`pub` cross-module access, cyclic import, `return` type mismatch, missing struct-literal field, duplicate field, assignment to parameter, non-constant module initializer, `void` field — each with expected `file:line:col`.
- **Acceptance:** all pos/neg fixtures match expectations; layout assertions (`DATA_LAYOUT.md` §9) pass.
- **Failure cases:** type rule found ambiguous → amend `TYPE_SYSTEM.md` + decision entry before coding around it.
- **Risks:** hash-table geometry (capacity recorded by amendment at M3, `DATA_LAYOUT.md` §7.3).
- **Deliverables:** checker + layout table + fixtures. **Next:** M4.

## M4 — Hydro IR
- **Objective:** verified architecture-independent IR + textual dump.
- **Prerequisites:** M3 (checked AST with type table + struct layouts).
- **Tasks:** AST→IR lowering (entry block with ALLOCA slots + param stores per `HYDRO_IR.md` §4.3; blocks for if/while/short-circuit with explicit BRs; GEP offsets from layout table; `STATIC_ADDR` for literals/module consts; CALL records per §4.4); verifier implementing §5 incl. definite-assignment analysis (§5.1); text dump (§6).
- **Files:** `compiler/ir/emit.s`, `compiler/ir/verify.s`, `compiler/ir/dump.s`, `tests/ir/`.
- **Interfaces:** `hydro_ir_emit(ast*) -> IRModule*`, `hydro_ir_verify(mod) -> status`, `hydro_ir_dump(mod, out*)`.
- **Dependencies:** M3; `HYDRO_IR.md` frozen schemas.
- **Positive tests:** IR goldens incl. `HYDRO_IR.md` §8 example and a locals/slots fixture; V4/V16/V18 (§7) accept.
- **Negative tests:** verifier fixtures V1–V3, V5–V15, V17 (§7) each rejected with internal-error status (hand-corrupted IR inputs).
- **Acceptance:** dumps match frozen format; verifier catches each rule violation and accepts the valid corpus.
- **Failure cases:** a valid lowered program rejected → the analysis or the emitter discipline is wrong; fix per §5.1 (never weaken to list-order).
- **Risks:** must-analysis bitset size for huge functions (universe = vreg count; documented linear-in-vregs memory).
- **Deliverables:** IR + verifier + dump + fixtures. **Next:** M5.

## M5 — x86-64 Backend
- **Objective:** SysV lowering of the full verified IR instruction set.
- **Prerequisites:** M0 (x86 path), M4; `ABI.md` §2.1/§2.3 and `HYDRO_IR.md` §4.
- **Tasks:** instruction selection (SysV scalar ABI §2.1, struct hidden-copy/hidden-return §2.3); naive regalloc + spill slots; frame layout (16 B alignment, no red-zone reliance); `.intel_syntax noprefix` emission; `.rodata` literals via `STATIC_ADDR`; **LOAD/STORE/GEP/ALLOCA** emission (required by M7); invokes `as`/`ld`.
- **Files:** `compiler/backend/x86_64/lower.s`, `runtime/_start_x86_64.s`, `tests/backend_x86_64/`.
- **Interfaces:** `hydro_x86_64_lower(ir*, out*) -> status`.
- **Dependencies:** M4, M0.
- **Positive tests:** exit-42 programs (`add(40,2)`, loop sum, 7-arg call, `f64` arg/return) (ABI §8 items 2–5,7,8,10 x86 half); struct-offset probe; struct-by-value round-trip (item 9); `.s` goldens reviewed.
- **Negative tests:** verifier-invalid IR fed directly to backend → refused (backend re-verifies or trusts only verified modules per driver order — behavior recorded); unsupported opcode → internal error, no partial output.
- **Acceptance:** binaries run with expected exit codes/stdout on the recorded host.
- **Failure cases:** alignment bug (item 8 probe) blocks M6/M7.
- **Risks:** stack-alignment bugs; spill-heavy frames.
- **Deliverables:** backend + `_start`. **Next:** M6.

## M6 — AArch64 Backend
- **Objective:** AAPCS64 lowering, independently implemented, exit-code parity with M5.
- **Prerequisites:** M5 (lessons), M0 AArch64 path; `ABI.md` §2.2/§2.3.
- **Tasks:** AAPCS64 lowering (x8 indirect struct return, `bl`, adrp/add relocations); independent regalloc/frames; full IR instruction set incl. LOAD/STORE/GEP/ALLOCA; qemu run harness.
- **Files:** `compiler/backend/aarch64/lower.s`, `runtime/_start_aarch64.s`, `tests/backend_aarch64/`.
- **Interfaces:** `hydro_aarch64_lower(ir*, out*) -> status`. No shared instruction-selection code with M5.
- **Dependencies:** M5, M0, M4.
- **Positive tests:** identical fixture corpus as M5 under `qemu-aarch64` (ABI §8 items 2–5,7–10 AArch64 half).
- **Negative tests:** same invalid-IR refusal as M5; qemu-unavailable path recorded as BLOCKED not passed.
- **Acceptance:** exit-code/stdout parity with M5 on every fixture.
- **Failure cases:** parity break → fix backend or record a spec-level divergence by decision entry (e.g. div UB already documented).
- **Risks:** AAPCS64 subtleties (x8, v8–v15 upper halves); qemu fidelity limits.
- **Deliverables:** backend + `_start`. **Next:** M7.

## M7 — Memory Foundation
- **Objective:** arena runtime + end-to-end pointer/array/struct semantics.
- **Prerequisites:** M5+M6 with LOAD/STORE/GEP/ALLOCA working (M5/M6 scope above); `MEMORY_MODEL.md` §4 contracts incl. §4.3 edges.
- **Tasks:** arena allocator `runtime/alloc_<arch>.s` (mmap chunks, `alloc` null-on-fail incl. size-0/overflow/oversize-align rules, `free` no-op, `arena_reset` munmap-all); `hydro_rt_*` symbols per `RUNTIME_AND_STDLIB.md` §4; zero-fill stays DEFERRED (no `std.mem` in v0.1.0 core).
- **Files:** `runtime/alloc_x86_64.s`, `runtime/alloc_aarch64.s`, `tests/memory/`, `examples/pointers.hyd`.
- **Interfaces:** external IR builtins `hydro_rt_alloc/free/arena_reset` (`HYDRO_IR.md` §4.4).
- **Dependencies:** M5, M6.
- **Positive tests:** `MEMORY_MODEL.md` §7.1 T1–T5, T7, T8 (both targets).
- **Negative tests:** T3 failure returns are tested as *defined* nulls; T6/T9 UB cases documented-not-executed.
- **Acceptance:** all T1–T5/T7/T8 pass both targets; semantics match `MEMORY_MODEL.md` §4.2 examples byte-for-byte (exit codes).
- **Failure cases:** chunk-bookkeeping bug corrupting earlier blocks → T4 blocks acceptance.
- **Risks:** mmap argument registers per arch (6 args both — verified at M0 probes); growth-path defects.
- **Deliverables:** allocator runtime + memory fixtures. **Next:** M8.

## M8 — Core Standard Library
- **Objective:** `std.io.println` end-to-end with link-on-use.
- **Prerequisites:** M7 (runtime + memory contracts); `RUNTIME_AND_STDLIB.md` §2 contract (HYD-DEC-019).
- **Tasks:** `std/io_<arch>.s` (`println` via write syscall + `'\n'`, partial-write loop, error-stop rule); link-on-import+reference rule in driver; integer formatting DEFERRED unless a decision entry scopes it in first.
- **Files:** `std/io_x86_64.s`, `std/io_aarch64.s`, `tests/stdlib/`, `examples/hello.hyd`.
- **Interfaces:** `std_io__println(ptr, len) -> void` (`RUNTIME_AND_STDLIB.md` §2); external IR builtin.
- **Dependencies:** M7.
- **Positive tests:** hello-world stdout byte-exact (`Hello, Hydrolang!\n`); long string > pipe buffer (partial writes); no-import program contains no io code (`nm` check).
- **Negative tests:** non-literal `println` argument rejected at M3-stage fixture; closed-fd run drops remainder and exits normally (error-stop rule).
- **Acceptance:** above pass both targets.
- **Failure cases:** short-write mishandling corrupts output → blocks M9 hello-world claims.
- **Risks:** syscall clobber (`rcx`/`r11` x86) bugs in handwritten loop.
- **Deliverables:** stdlib io + fixtures. **Next:** M9.

## M9 — Compiler CLI
- **Objective:** full `hydro` driver surface.
- **Prerequisites:** M8 (complete pipeline M1–M8).
- **Tasks:** subcommands `build/run/check/version/help` (`LANGUAGE_SPEC.md` §6); `hydro.toml` subset parser (hand-written, unknown-key = error); target/output flags; run = build + fork/exec/wait child, propagate exit status; temp-file cleanup; no partial executable on failure.
- **Files:** `compiler/driver/main.s`, `compiler/driver/config.s`, `tests/cli/`.
- **Interfaces:** CLI per `LANGUAGE_SPEC.md` §6 (exact strings frozen by CLI goldens).
- **Dependencies:** M1–M8.
- **Positive tests:** each subcommand happy path; `hydro run` returns child's 42; build via `hydro.toml` and via single file; `check` produces no binary.
- **Negative tests:** wrong target/flag → usage + exit ≠ 0; missing `hydro.toml` for directory build → error; compile error leaves no output file (asserted absent).
- **Acceptance:** CLI surface exactly as specified; only implemented commands documented as working.
- **Failure cases:** leftover temp `.s` on error path → blocks acceptance.
- **Risks:** fork/exec argument marshalling in Assembly.
- **Deliverables:** driver + CLI fixtures. **Next:** M10.

## M10 — Integration and Release
- **Objective:** whole-corpus verification + honest 0.1.0-alpha report.
- **Prerequisites:** M9; executed M0–M9 suites (documentation alone never suffices).
- **Tasks:** full corpus both targets via `tests/run_all.sh`; cross-arch parity corpus (`TESTING_STRATEGY.md` category 11); reproducible-build check (two builds byte-identical, recorded); docs accuracy pass (status upgrades only with evidence); benchmark baselines recorded per `BENCHMARK_STRATEGY.md` (no claims without data); Assembly-only repository audit (REQ-02); release notes.
- **Files:** `tests/run_all.sh`, `docs/` amendments, release notes.
- **Dependencies:** M0–M9.
- **Positive tests:** every category in `TESTING_STRATEGY.md` §2 green on recorded environments.
- **Negative tests:** deliberately broken fixture goes red (harness sanity); any red suite blocks release and is documented as a known issue.
- **Acceptance:** M0–M9 suites green on recorded envs; `hydro 0.1.0-alpha` report issued honestly per category (Implemented/Specified/Deferred).
- **Failure cases:** any red suite blocks release; waivers only as decision-log entries with expiry.
- **Risks:** environment drift between milestone recordings.
- **Deliverables:** release candidate + records. **Next:** post-v0.1.0 decisions (general heap, generics, register-classified structs — each needs its own decision entry).

## 6. Benchmarks
Protocol in `BENCHMARK_STRATEGY.md` (supersedes former §6 here).

## 7. First coding task (Session 02)
**Session 02 — M0 Toolchain Validation**, exactly as M0 above, beginning with
read-only environment diagnostics. Rationale: all production code is Assembly;
nothing can be assembled until one proven toolchain path exists per target.

## 8. Definition of done
Specs-first fixes; executed tests with recorded env/results; golden changes
reviewed; status labels upgraded only with evidence (`DECISION_LOG.md`).