# Hydrolang — Decision Log and Requirements Traceability

- **Purpose:** every consequential decision, its justification, and its
  verification path. Amendments append entries; never rewrite history.
- **Status:** living document; entries HYD-DEC-001…014 frozen Session 01.1;
  HYD-DEC-015…020 added Session 01.2, HYD-DEC-021 in 01.3 (amendments, not rewrites: the entries
  they supersede remain as history and say so). Status labels: DECIDED =
  frozen decision (= FROZEN in Session 01.2 brief terminology), SPECIFIED =
  documented sufficiently to implement, VERIFIED = confirmed by executed
  tests/evidence, IMPLEMENTED = code exists, DEFERRED = post-v0.1.0,
  UNRESOLVED = open. Nothing in HYD-DEC-001…021 is VERIFIED or IMPLEMENTED.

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


### HYD-DEC-015: Normative data layouts (DATA_LAYOUT.md) — Status: DECIDED (SPECIFIED)
- **Previous decision:** `ARCHITECTURE.md` §9 stated Token = 24 B and AST Node = 48 B with no derivation; HYDRO_IR §3 gave partial field lists.
- **New decision:** `DATA_LAYOUT.md` is normative. Token = 32 B (kind@0, text_len@4, text_ptr@8, loc@16); AST Node = 64 B linked-tree (`first_child`/`next_sibling`, `str_id` interning, `imm` payload, kind enum §6.2); SourceLoc = 16 B retained (01.1 was correct); SourceFile 56 B; LexerState 48 B; Symbol 56 B; Scope 32 B; TypeDesc 48 B; StructDesc 48 B / StructField 32 B; Diagnostic 48 B; BackendOutputBuffer 24 B. ParserState, intern table, hash geometry, verifier bitsets are explicit abstract interfaces (§7.10). All sizes proven by offset calculation; identical on both LP64 targets (§1.1 proof).
- **Reason:** 01.1 sizes matched no packing of their own fields (Token fields alone end at 40 B; Node fields at ≥72 B) and 3 fixed children cannot hold arbitrary lists.
- **Alternatives considered:** keeping 24/48 B with smaller fields (loc alone is 16 B — impossible for Token); variable-size tagged-union AST nodes (rejected: bump-allocator simplicity + golden stability; revisit only with benchmark evidence).
- **Consequences:** M1/M2 interfaces change sizes; `ARCHITECTURE.md` §9 rows updated. Affected: `DATA_LAYOUT.md`, `ARCHITECTURE.md`, `GRAMMAR.md` (node targets), `HYDRO_IR.md` §3, M1–M4.
- **Verification:** layout assertion fixtures `DATA_LAYOUT.md` §9 (M1–M4).

### HYD-DEC-016: Grammar implementability repairs (amends HYD-DEC-004) — Status: DECIDED (SPECIFIED)
- **Previous decision:** HYD-DEC-004 (newline terminators, parser-applied continuation via lookahead, 1-token lookahead suffices, precedence via recursive descent); grammar contained `type = type "*"`, a separate `lvalue` production, and cast expressions that took no postfix suffixes.
- **New decision:** (a) `type = atomic_type { "*" }` — no left recursion anywhere (§7 audit). (b) NEWLINE suppression moves to the **lexer** (`GRAMMAR.md` §1.2 rules 1–3); parser additionally skips NEWLINEs only in struct literals / before `else` / between statements. Max lookahead is **2 tokens** (struct-literal decision). (c) Assignment parsed as `expr [= expr]` with the assignable predicate (`GRAMMAR.md` §4) — `*p = 1` works, `a + b = 1` errors at `=`. (d) Cast results take postfix suffixes (`cast<T>(x)[0]` parses). (e) Struct literals suppressed in if/while conditions except inside `()`/call args/index/cast operands (§3.4). (f) Primitive type names are reserved (parser-level, §1.4). (g) Exact terminator cases table (§3.2), incl. optional terminator before `}`/EOF and newline-before-operator terminating.
- **Reason:** 01.1 grammar was not implementable as written by the claimed strategy: left recursion, `*p =` unparseable, cast-index unparseable, `while ready {}` ambiguous, and "1-token lookahead" contradicted the parser-applied continuation rule (b) which needs next-token inspection — all resolved lexically or with a bounded 2-token peek.
- **Alternatives considered:** parser-side continuation with 2-token lookahead everywhere (rejected: spreads newline logic across parser; lexer rules 1–3 are purely lexical and token-dump testable); requiring parentheses around all condition struct literals only at outermost level (not decidable — see §3.4).
- **Consequences:** HYD-DEC-004's precedence/operator/freeze intent stands; its lookahead claim is corrected. Affected: `GRAMMAR.md` (rewritten), `DATA_LAYOUT.md` §7.1 (LexerState), M1/M2.
- **Verification:** `tests/lexer` token dumps (N2–N6 suppression), `tests/parser` + `tests/grammar` (N1–N20).

### HYD-DEC-017: IR schemas + definite-assignment verifier (amends HYD-DEC-013) — Status: DECIDED (SPECIFIED)
- **Previous decision:** HYD-DEC-013 non-SSA IR; `HYDRO_IR.md` §3 layouts (Instr 24 B with `type_tag:u8`, duplicate terminator fields in BasicBlock, CALL via unspecified side array, ALLOCA with align "in src1 type"); §5 rule 2 approximated defined-before-use by linearized block order.
- **New decision:** Instr = 32 B (`op/result_type/dst/src1/src2/reserved/imm`, type_id u32); terminator stored **once** in BasicBlock fields (64 B), never as an instruction; no fall-through (successors only from terminators); CALL fully schematized (src1=fn index, src2=arg count, imm=`CallArgs*` {count,args[]} IR-arena-owned, dst/result rules, external-builtin signature table); ALLOCA schematized (src1=count vreg or -1+imm count, elem from result pointer type, align=alignof(elem), stack-only, no failure return); `STATIC_ADDR` added for statics; opcode table frozen (§4.2, gaps invalid); verifier rule 2 replaced by the definite-assignment must-analysis of §5.1 (entry=params, intersection meet over reachable preds, fixpoint, unreachable-block exemption scope stated).
- **Reason:** block-list order is neither dominance nor reachability — 01.1 rule 2 both accepts invalid diamonds/loops and misstates validity; CALL/ALLOCA as written were not implementable without inventing storage/fields.
- **Alternatives considered:** SSA conversion (rejected: HYD-DEC-013 non-SSA rationale stands; must-analysis is the correct non-SSA check); "verifier trusts emitter discipline" (rejected: M4 negative fixtures require real checking).
- **Consequences:** M4 verifier is a real dataflow analysis (bitsets over vregs); backends must accept any §5-valid module. Affected: `HYDRO_IR.md` (rewritten), `ARCHITECTURE.md` §3/§6/§9, M4–M6.
- **Verification:** fixtures V1–V18 (`HYDRO_IR.md` §7) at M4; parity M5/M6.

### HYD-DEC-018: Struct-by-value ABI rule (completes HYD-DEC-003) — Status: DECIDED (SPECIFIED)
- **Previous decision:** `ABI.md` §2 deferred struct classification to M5 ("backend must record which rule M5 implements").
- **New decision:** v0.1.0 never uses register classification for aggregates. Struct arguments: caller copies value to a temporary and passes its address as an ordinary pointer-class argument in declared position. Struct returns: hidden result pointer as first hidden integer argument (x86-64 `rdi`; AArch64 `x8`), callee writes `*hidden` and returns it in rax/x0. Scalars follow SysV/AAPCS64 exactly, with Hydrolang-defined sub-64-bit extension (zero unsigned/`bool`/`char`, sign signed) for args and returns, and uniform 8-byte stack slots. Register-classified struct passing DEFERRED (new decision required; it would change call ABI).
- **Reason:** classification algorithms (SysV eightbyte merging; AAPCS64 HFA/16-byte/composite rules) are the most error-prone part to specify from summaries for two handwritten backends; the hidden-pointer forms are subsets of both platforms' own rules, fully self-consistent for Hydrolang-to-Hydrolang calls, and need no classification code. Runtime/stdlib take no structs in v0.1.0.
- **Alternatives considered:** full SysV classify + AAPCS64 aggregate rules (rejected for v0.1.0: complexity/risk disproportionate; C-interop is already DEFERRED); size cap ≤16 B register passing (rejected: still needs classification for correctness).
- **Consequences:** `ABI.md` §2 rewritten (§2.3), §8 item 9 added; M5/M6 scope fixed. The §2.3 stack-slot deviation is recorded for P1-1 closure at M0.
- **Verification:** ABI probes §8 items 3, 9, 10 at M5/M6; M0 text re-check (P1-1).

### HYD-DEC-019: Allocator edges + println contract (completes HYD-DEC-008/009) — Status: DECIDED (SPECIFIED)
- **Previous decision:** arena semantics frozen at the headline level (`free` no-op, `arena_reset` wholesale, null-on-failure); `println` = `std_io__println(ptr, len)` with no return/partial-write/error contract.
- **New decision:** `MEMORY_MODEL.md` §4.3: non-power-of-two align = UB precondition; align > 4096, size 0, size+align overflow, mmap failure → defined `null` with arena state preserved; growth = new chunk `max(64 KiB, roundup(size+align−1,4096))`, remainder wasted; `arena_reset` munmaps all chunks and clears state (next alloc mmaps fresh); `free` implementation ignores its argument (language-level validity in §2); complete no-hidden-allocation catalog. `RUNTIME_AND_STDLIB.md` §2: `println` takes exactly one string-**literal** argument (semantic rule), assembly signature `(ptr,len) -> void`, mandatory partial-write loop, write-error → stop-and-return dropping remainder (never traps), allocation-free, link-on-use mechanism defined.
- **Reason:** edge cases were unspecified (size 0, overflow wrap risk in bump+align arithmetic, reset retention ambiguity, partial-write correctness for pipes >64 KiB) — each is a silent-divergence risk between two backend/runtime implementers.
- **Alternatives considered:** reset-retains-first-chunk (rejected: two code paths); `println` returning status (rejected: source signature is `void`; error-swallowing is defined and tested instead); size-0 returning a unique pointer (rejected: implies storage that does not exist).
- **Consequences:** M7/M8 tests T1–T9 + println fixtures are now exact. Affected: `MEMORY_MODEL.md` §4.3/§7.1, `RUNTIME_AND_STDLIB.md` §2/§6, M7/M8.
- **Verification:** `tests/memory` T1–T9, `tests/stdlib` contract fixtures, both targets.

### HYD-DEC-020: Module-model completions — Status: DECIDED (SPECIFIED)
- **Previous decision:** unspecified: module naming, module-level `let` initializer semantics/evaluation, parameter mutability ("Assignment: var only" without addressing params), empty-struct and zero-length-array legality, string-literal module constants.
- **New decision:** (a) Module name = source-file stem (unique, valid identifier; duplicates are driver errors). (b) Module-level `let` initializer must be a **constant expression** (literals, null, casts/unary/binary over constants, struct literals of constants, references to earlier module constants) evaluated at compile time into static data; calls/index/deref/`var` references are semantic errors. No module-level mutable `var` in v0.1.0. (c) Parameters are **immutable bindings**. (d) Empty structs and zero-length arrays are semantic errors. (e) String literals as module-constant initializers are rejected (only `println` consumes them in v0.1.0).
- **Reason:** each point forced an implementer guess with observable divergence (init order, assignment legality, size-0 types); compile-time constants are the smallest coherent module model matching "const" naming and static-data-only runtime.
- **Alternatives considered:** runtime-ordered global initialization (rejected: needs init-order rules + runtime init code paths for zero benefit in v0.1.0); mutable parameters (rejected: contradicts TYPE_SYSTEM "var only" surface and §2.3 ABI read-only struct params).
- **Consequences:** `LANGUAGE_SPEC.md` §1/§3, `GRAMMAR.md` §6, `TYPE_SYSTEM.md` §2/§4 updated. Affected documents as listed; M3/M9 (driver duplicate-stem check).
- **Verification:** M3 semantic fixtures; M4 static-data goldens; M9 driver error fixture.
### HYD-DEC-021: SourceFile.line_count stored explicitly (amends HYD-DEC-015) — Status: DECIDED (SPECIFIED)
- **Previous decision:** HYD-DEC-015 left `SourceFile` offset 4 as reserved=0 and said the line count (referenced by the `line_starts` invariant) is derived, not stored.
- **New decision:** offset 4 is `line_count: u32`. Derivation by sentinel scan is ambiguous when the file ends with a newline (final empty line start == len == sentinel).
- **Reason:** Session 01.3 audit finding F-01.3-04 — the invariant was unimplementable as stated for files ending in a newline.
- **Alternatives considered:** forbid trailing empty line semantics (changes line numbering); scan with `< len` plus a separate EOF rule (fragile, duplicates state).
- **Consequences:** no size/offset change (56 B unchanged); M1 source-manager task fills the field. Affected: `DATA_LAYOUT.md` §4.
- **Verification:** M1 source-manager fixtures incl. trailing-newline and empty files.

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
| REQ-13 | Compiler-internal layouts proven, no unjustified sizes | `DATA_LAYOUT.md`, `ARCHITECTURE.md` §9 | M1–M4 | layout assertions (§9 there) |
| REQ-14 | Grammar RD-implementable: no left recursion, bounded lookahead, exact newline rules | `GRAMMAR.md` §1–§3, §7 | M1, M2 | token dumps + N1–N20 fixtures |
| REQ-15 | IR def/use verification correct for arbitrary CFG (non-SSA must-analysis) | `HYDRO_IR.md` §5–§5.1 | M4 | V1–V18 fixtures |
| REQ-16 | ABI complete per-arch incl. struct-by-value rule | `ABI.md` §2, §6–§8 | M0, M5, M6 | ABI §8 probes 1–10 |
| REQ-17 | Allocator edges + println contract fully defined | `MEMORY_MODEL.md` §4.3, `RUNTIME_AND_STDLIB.md` §2 | M7, M8 | T1–T9 + stdlib fixtures |
| REQ-18 | Module model complete (naming, consts, param mutability) | `LANGUAGE_SPEC.md` §1/§3, `GRAMMAR.md` §6 | M3, M9 | semantic + CLI fixtures |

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
