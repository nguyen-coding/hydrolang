# Hydrolang — Decision Log and Requirements Traceability

- **Purpose:** every consequential decision, its justification, and its
  verification path. Amendments append entries; never rewrite history.
- **Status:** living document; entries HYD-DEC-001…014 frozen Session 01.1.

## 1. Decisions

### HYD-DEC-001: Initial targets — Status: DECIDED
- **Context:** two architectures required from the start.
- **Options:** single-arch first (defer AArch64) vs dual from day one.
- **Selected:** x86-64 Linux + AArch64 Linux (ELF), one spec + one IR,
  independent backends.
- **Justification:** project identity requires both; IR neutrality is cheapest
  to preserve before backends ossify.
- **Consequences:** every backend milestone runs twice; qemu/cross toolchain
  required. Affected: `ABI.md`, `ARCHITECTURE.md`, all milestones.
- **Verification:** requirement REQ-01 tests (M0, M5, M6 parity).

### HYD-DEC-002: Assembly-only production, tooling distinction — Status: DECIDED
- **Context:** production components vs build/test tooling blurred in Session 01.
- **Selected:** compiler/runtime/stdlib = Assembly only. Shell scripts,
  assemblers, linkers, emulators, ELF tools = development tooling, never
  shipped inside generated programs.
- **Consequences:** no C/Python helpers for production logic; test harness
  may be shell. Affected: `PRD.md` §3, `RUNTIME_AND_STDLIB.md` §1.
- **Verification:** repository audit greps (M10); code review.

### HYD-DEC-003: Toolchain, dialects, link model — Status: DECIDED (verification EXPERIMENTAL at M0)
- **Options:** NASM (x86-only — rejected), GNU as both, LLVM-as both (rejected:
  mandatory-LLVM spirit + extra dependency).
- **Selected:** GNU `as`/`ld`; x86 `.intel_syntax noprefix`, AArch64 default;
  static non-PIE ELF, entry `_start`, no libc, no `PT_INTERP`; syscalls
  x86-64 write=1/mmap=9/exit=60, AArch64 write=64/mmap=222/exit=93
  (kernel-verified Session 01.1, `ABI.md` R3/R4).
- **Justification:** only single-dialect option covering both ISAs.
- **Consequences:** PIE/dynamic deferred; golden `.s` fixtures freeze forms.
- **Verification:** M0 spike + `ABI.md` §7 plan (P1-1 until run).

### HYD-DEC-004: Grammar freeze — Status: DECIDED
- **Selected:** newline terminators with the §1 continuation rules
  (`GRAMMAR.md`); only `&&`/`||`/`!` (`and/or/not/as` are identifiers);
  struct literals `T { f: e, … }` all-fields-once; blocks required for
  if/while; precedence table §3; recursive descent, 1-token lookahead;
  no error recovery (first error aborts).
- **Justification:** brief examples are semicolon-free; a lexer-emitted
  NEWLINE + parser continuation keeps the Assembly parser deterministic
  and small. Symbol operators match C-family expectations of the audience.
- **Consequences:** `return` followed by newline returns void (tested).
- **Verification:** `tests/lexer`, `tests/parser`, `tests/grammar` (M1/M2).

### HYD-DEC-005: Literal typing ladder — Status: DECIDED
- **Selected:** context type if literal fits, else `i32 → i64 → u64`, else
  error; floats default `f64`; never silent widen/narrow of fitting checks.
- **Verification:** `tests/types` positives/negatives (M3).

### HYD-DEC-006: Compatibility and casts — Status: DECIDED
- **Selected:** assignment = identical types (+ `null`→pointer, literals);
  all conversions via `cast<T>` with the `TYPE_SYSTEM.md` §5 table
  (int↔int modulo, float→int truncation w/ UB out-of-range, provenance for
  pointer casts). Indexing requires `usize` exactly.
- **Verification:** `tests/types` conversion fixtures (M3).

### HYD-DEC-007: Pointer validity and provenance — Status: DECIDED
- **Selected:** validity/UB rules + provenance restoration rule
  (`MEMORY_MODEL.md` §2); no bounds/null checks generated in v0.1.0;
  Hydrolang does not promise complete memory safety with raw pointers.
- **Verification:** `tests/memory` positive cases; invalid cases documented
  as UB (not executed as pass/fail where behavior is hardware-defined).

### HYD-DEC-008: Allocator = bump arena over mmap — Status: DECIDED
- **Options evaluated:** page-per-alloc, arena, fixed-buffer, pool, free-list
  (table `MEMORY_MODEL.md` §4.1).
- **Selected:** arena. `alloc` null-on-failure (never traps); `free` is a
  **no-op under the arena**; `arena_reset` reclaims wholesale. General heap
  DEFERRED as a post-v0.1.0 experiment (it would change `free` semantics —
  a new decision, not a silent swap).
- **Justification:** smallest Assembly runtime; predictable cost; matches
  compiler-internal arena discipline.
- **Verification:** M7 memory tests both targets, growth >64 KiB, fail path.

### HYD-DEC-009: Runtime/stdlib boundary; `println` mechanism — Status: DECIDED
- **Selected:** five-layer model (`RUNTIME_AND_STDLIB.md` §1). `println` =
  ordinary Assembly stdlib call `std_io__println(ptr,len)`, linked on
  import+reference; compiler only materializes the literal (generated op).
  `alloc/free/arena_reset` = runtime services, linked on reference.
  Minimum runtime = `_start` (+ used services only).
- **Verification:** M8 `nm`-absence + stdout tests.

### HYD-DEC-010: `hydro.toml` and CLI — Status: DECIDED
- **Selected:** `hydro.toml` subset schema (`RUNTIME_AND_STDLIB.md` §5),
  hand-parsed (no TOML library); subcommands `build/run/check/version/help`;
  `run` = build + exec native child (never an interpreter benchmark).
- **Verification:** M9 CLI tests; `hydro.toml.example` ships unvalidated
  until M9 (labelled as such).

### HYD-DEC-011: Deferred language features — Status: DECIDED
- **Selected:** function types/pointers, type aliases, generics, array
  literals, string variables, `for/break/continue`, closures, classes:
  DEFERRED post-v0.1.0 (no grammar productions; reject cleanly).

### HYD-DEC-012: Error handling v0.1.0 — Status: DECIDED
- **Selected:** explicit return codes + null-on-alloc-failure + compile-time
  diagnostics. `Result<T>` DEFERRED (needs generics or a concrete sum type,
  both deferred by 011).

### HYD-DEC-013: Hydro IR — Status: DECIDED
- **Selected:** non-SSA three-address IR, frozen layouts/opcodes/validation
  (`HYDRO_IR.md`). Optimizer = identity in v0.1.0.
- **Verification:** M4 goldens + verifier negatives; M5/M6 parity fixtures.

### HYD-DEC-014: Component/data-structure freeze — Status: DECIDED
- **Selected:** per-component responsibilities/structures/tests
  (`ARCHITECTURE.md` §9), strict downward dependencies, pass ordering §10.

## 2. Requirements traceability

| Req ID | Requirement | Specification | Milestone | Verification test |
|---|---|---|---|---|
| REQ-01 | Both targets produce working native ELF | `ABI.md`, `PRD.md` §3 | M0, M5, M6, M10 | exit-42 parity, `readelf` checks |
| REQ-02 | Assembly-only production code | `PRD.md` §3, `RUNTIME_AND_STDLIB.md` §1 | all | repo audit (M10) |
| REQ-03 | Deterministic grammar, frozen syntax | `GRAMMAR.md` | M1, M2 | lexer/parser/grammar goldens + invalid fixtures |
| REQ-04 | Strong static typing, no implicit conversions | `TYPE_SYSTEM.md` | M3 | type pos/neg suites |
| REQ-05 | Explicit memory, no hidden allocs, arena semantics | `MEMORY_MODEL.md` | M7 | memory suite both targets |
| REQ-06 | ABI-correct calls/frames both arches | `ABI.md` §2, §7 | M5, M6 | ABI §7 items 2–8 |
| REQ-07 | Minimal runtime, no libc | `RUNTIME_AND_STDLIB.md` §3, `ABI.md` §3 | M0, M7, M8 | `ldd` "not dynamic", `nm` link-on-use checks |
| REQ-08 | `std.io.println` hello-world | `RUNTIME_AND_STDLIB.md` §2 | M8 | byte-exact stdout |
| REQ-09 | CLI + `hydro.toml` | `LANGUAGE_SPEC.md` §6 | M9 | CLI test matrix |
| REQ-10 | No performance claims without data | `BENCHMARK_STRATEGY.md` | M10 | benchmark records attached to any claim |
| REQ-11 | Diagnostics with locations, no partial output | `ARCHITECTURE.md` §4 | M1–M9 | error fixtures exit≠0 + location match |
| REQ-12 | IR is target-neutral | `HYDRO_IR.md` §1, §5 | M4 | verifier rejects target values |

## 3. References (external technical sources)

| # | Title / org | URL | Relevant section → decision supported |
|---|---|---|---|
| R1 | System V AMD64 psABI — x86-64 psABI project | https://gitlab.com/x86-psABIs/x86-64-ABI | Calling convention, stack alignment → `ABI.md` §2 (x86-64). Reached Session 01.1; full PDF re-verification at M0 (P1-1). |
| R2 | AAPCS64 (IHI 0055) — Arm | https://developer.arm.com/documentation/ihi0055/latest/ | Register/stack rules → `ABI.md` §2 (AArch64). Reached; re-verify at M0. |
| R3 | Linux `syscall_64.tbl` — kernel.org | https://raw.githubusercontent.com/torvalds/linux/master/arch/x86/entry/syscalls/syscall_64.tbl | x86-64 syscall numbers → `ABI.md` §3. **Fetched & verified Session 01.1.** |
| R4 | Linux `asm-generic/unistd.h` — kernel.org | https://raw.githubusercontent.com/torvalds/linux/master/include/uapi/asm-generic/unistd.h | AArch64 numbers (64/93/215/222) → `ABI.md` §3, `RUNTIME_AND_STDLIB.md` §4. **Fetched & verified.** |
| R5 | `exit(2)` man page — man7.org | https://www.man7.org/linux/man-pages/man2/exit.2.html | Exit status truncation → `ABI.md` §3 test 7. |
| R6 | ELF Generic ABI — gABI (via R1/R2 projects) | https://gitlab.com/x86-psABIs/x86-64-ABI | Object/relocation model → `ABI.md` §6. |

Environment limitation (Session 01.1): no assembler/linker/binutils locally,
so R1/R2 claims are SPECIFIED from canonical summaries, not tool-verified;
M0 closes this. No citation here is fabricated — R3/R4 numbers were read
from the fetched files this session.
