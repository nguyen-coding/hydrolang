# Hydrolang — Specification Audit (Session 01.2)

- **Purpose:** the cross-document consistency record for Session 01.2:
  issue register, traceability table, and remaining open items.
- **Scope:** all of `docs/` plus `README.md`, `AGENTS.md`, `CONTRIBUTING.md`
  as of commit `f9a8267` (Session 01.1) → Session 01.2 revisions.
- **Status:** SPECIFIED audit. No requirement below is VERIFIED or
  IMPLEMENTED; verification happens at M0–M10 per the plan.

## 1. Audit method

Every document was read in full (01.2 Phase 0), every structure size was
re-derived arithmetically, the grammar was audited production-by-production
for left recursion/lookahead, the IR verifier rule was checked against CFG
semantics (diamond/loop counterexamples), and ABI sections were checked
arch-by-arch for copied assumptions. After editing, all affected documents
were re-read and grepped for stale claims (§4 checks).

## 2. Issue register

### P0 — would block correct independent implementation

| ID | Issue (01.1 state) | Resolution (01.2) | Doc |
|---|---|---|---|
| P0-1 | Token "24 B" and AST Node "48 B" matched no packing of their fields (true ends: 40 B / ≥72 B); Node's 3 fixed children cannot hold arbitrary lists | Recomputed layouts: Token 32 B, Node 64 B linked-tree; every other structure tabulated or declared abstract with rationale | `DATA_LAYOUT.md`, HYD-DEC-015 |
| P0-2 | `type = type "*"` direct left recursion | `type = atomic_type { "*" }`; full left-recursion audit (§7 table) | `GRAMMAR.md` §2, HYD-DEC-016 |
| P0-3 | Newline continuation assigned to parser with "1-token lookahead" claim that rule (b) contradicts; terminator production informal | Suppression moved to lexer (3 lexical rules); exact terminator case table; max lookahead 2 stated | `GRAMMAR.md` §1.2/§3/§7, HYD-DEC-016 |
| P0-4 | `lvalue` production: `*p = 1` unparseable; assign/expr dispatch needs unbounded lookahead | `assign_or_expr_stmt` + assignable predicate (§4) | `GRAMMAR.md` §2/§4 |
| P0-5 | Cast results took no postfix suffixes (`cast<T>(x)[0]` unparseable) | `postfix_expr` bases on `cast_or_primary` | `GRAMMAR.md` §2 |
| P0-6 | Struct literal vs block in `while ready {}` ambiguous; condition rule undecidable as stated | Condition-context suppression flag with re-enable delimiters | `GRAMMAR.md` §3.4 |
| P0-7 | Primitive type names in `primitive` production but absent from keyword list (`var i32: i32`) ambiguous | Reserved-type-name rule (parser-level) | `GRAMMAR.md` §1.4 |
| P0-8 | IR verifier rule 2: linearized block order treated as dominance — accepts invalid diamond/loop uses | Definite-assignment must-analysis (fixpoint, reachable-pred meet, unreachable scope) | `HYDRO_IR.md` §5.1, HYD-DEC-017 |
| P0-9 | IR CALL args in unspecified side array; ALLOCA align "in src1 type" meaningless; BasicBlock duplicated terminator storage; IRFunction/IRModule missing counts/arrays | Complete schemas: CallArgs record, ALLOCA src1/imm rule, single terminator storage, all counts tabulated | `HYDRO_IR.md` §3–§4, HYD-DEC-017 |
| P0-10 | No fall-through rule (list order silently implied as CFG edges) | Successors only from terminators; explicit BR required | `HYDRO_IR.md` §4.1 |

### P1 — would cause divergent implementations

| ID | Issue | Resolution | Doc |
|---|---|---|---|
| P1-1 | psABI/AAPCS64 register rules SPECIFIED from summaries, full texts not re-verified; §2.3 Hydrolang stack-slot deviation from psABI narrower slots | Rules stated completely as Hydrolang normative; deviation explicitly recorded; closure = M0 text check + probes. **CLOSED by M0** (primary texts reviewed, `ABI.md` §8 probes executed and passed on both targets; deviation stands as a deliberate Hydrolang-to-Hydrolang rule; C-interop remains DEFERRED) | `ABI.md` §2.3/§7/§9 |
| P1-2 | Struct-by-value classification deferred to M5 guessing | Hidden-copy argument + hidden-result return on both arches (x86 `rdi`, AArch64 `x8`); classification DEFERRED | `ABI.md` §2.3, HYD-DEC-018 |
| P1-3 | Sub-64-bit arg/return extension unspecified (upper bits) | Defined: zero-extend unsigned/bool/char, sign-extend signed (args + returns, both arches) | `ABI.md` §2.1/§2.2 |
| P1-4 | Module naming, module-`let` evaluation, param mutability, empty struct, zero-length array all unspecified | File-stem module names; compile-time constant initializers; params immutable; empty/zero rejected | HYD-DEC-020, `GRAMMAR.md` §6 |
| P1-5 | Allocator edges undefined (size 0, overflow, align bounds, reset retention) | §4.3 table + growth/reset rules; overflow runtime-checked → null | `MEMORY_MODEL.md` §4.3, HYD-DEC-019 |
| P1-6 | `println` no return/partial-write/error contract; non-literal args ambiguous | Full contract table: `(ptr,len)->void`, mandatory partial-write loop, error-stop, literal-only arg | `RUNTIME_AND_STDLIB.md` §2, HYD-DEC-019 |
| P1-7 | "No hidden allocations" asserted without catalog | Complete catalog + allocation-visibility rule for future stdlib | `MEMORY_MODEL.md` §4.3, `RUNTIME_AND_STDLIB.md` §6 |
| P1-8 | Roadmap milestones missing fields (negative tests, risks, dependencies); M7 silently assumed backend memory ops | Uniform milestone template; M5/M6 explicitly implement LOAD/STORE/GEP/ALLOCA; dependency chain §intro | `IMPLEMENTATION_PLAN.md` |
| P1-9 | Benchmark methods vague ("measured", comparator levels unstated) | Exact method per metric; ≥5 runs median+range; warm-up; correctness gate | `BENCHMARK_STRATEGY.md` |

### P2 — consistency/editorial (fixed)

| ID | Issue | Resolution |
|---|---|---|
| P2-1 | `ARCHITECTURE.md` §5 cited `MEMORY_MODEL.md` §6 for compiler-internal memory (it is §7) | Fixed to §7 |
| P2-2 | `ABI.md` cited `DECISION_LOG.md` §5 for references (it is §3) | Fixed (§3) |
| P2-3 | `HYDRO_IR.md` §7 example named functions `main__add`/`main()` confusingly vs mangling rules | Example now module-qualified (`main.add`), ELF mapping stated |
| P2-4 | `TYPE_SYSTEM.md` `void` size/align shown as "—" | 0/0 with never-allocated semantics |
| P2-5 | String-literal type "`[u8; N]` conceptually" with no materialization | `STATIC_ADDR` ptr+len defined; module-const strings rejected |
| P2-6 | Status taxonomy in PRD lacked FROZEN alias used by Session 01.2 brief | Equivalence DECIDED = FROZEN recorded (PRD + DECISION_LOG preamble) |
| P2-7 | `AGENTS.md` environment section stale (Session 01 sandbox) | Re-verified 01.2 Windows host facts recorded |
| P2-8 | `README.md` doc map missing new docs | Rows added |

## 3. Requirement traceability

| Req | Requirement | Source doc | Implementation doc | Test (milestone) | Status |
|---|---|---|---|---|---|
| REQ-01 | Both targets produce working native ELF | `PRD.md` §3 | `ABI.md`, `HYDRO_IR.md` | M0 probes; M5/M6 parity (exit 42) | SPECIFIED |
| REQ-02 | Assembly-only production code | `PRD.md` §3 | `RUNTIME_AND_STDLIB.md` §1 | repo audit (M10) | SPECIFIED |
| REQ-03 | Deterministic grammar, frozen syntax | `GRAMMAR.md` | `GRAMMAR.md` §7 parser spec | lexer/parser/grammar goldens + N1–N20 (M1/M2) | SPECIFIED |
| REQ-04 | Strong static typing, no implicit conversions | `TYPE_SYSTEM.md` | `TYPE_SYSTEM.md` §4–§5 | type pos/neg (M3) | SPECIFIED |
| REQ-05 | Explicit memory, no hidden allocs, arena semantics | `MEMORY_MODEL.md` | `MEMORY_MODEL.md` §4 | T1–T9 both targets (M7) | SPECIFIED |
| REQ-06 | ABI-correct calls/frames both arches | `ABI.md` §2 | `ABI.md` §2.1–§2.4 | §8 probes 2–5, 9, 10 (M5/M6) | SPECIFIED |
| REQ-07 | Minimal runtime, no libc | `RUNTIME_AND_STDLIB.md` §3 | `ABI.md` §3/§6 | `ldd`/`readelf` checks (M0/M8) | SPECIFIED |
| REQ-08 | `std.io.println` hello-world | `RUNTIME_AND_STDLIB.md` §2 | contract table §2 | byte-exact stdout + partial-write (M8) | SPECIFIED |
| REQ-09 | CLI + `hydro.toml` | `LANGUAGE_SPEC.md` §6 | `RUNTIME_AND_STDLIB.md` §5 | CLI matrix (M9) | SPECIFIED |
| REQ-10 | No performance claims without data | `BENCHMARK_STRATEGY.md` | `BENCHMARK_STRATEGY.md` §1–§2 | dataset attached to any claim (M10) | SPECIFIED |
| REQ-11 | Diagnostics with locations, no partial output | `ARCHITECTURE.md` §4 | `DATA_LAYOUT.md` §7.8 | error fixtures with `file:line:col` (M1–M9) | SPECIFIED |
| REQ-12 | IR is target-neutral | `HYDRO_IR.md` §1 | `HYDRO_IR.md` §4.2/§5 | verifier rejects non-§4.2 opcodes (M4) | SPECIFIED |
| REQ-13 | Layouts proven; no unjustified sizes | `DATA_LAYOUT.md` | `DATA_LAYOUT.md` §3–§7 | offset assertions (M1–M4) | SPECIFIED |
| REQ-14 | Grammar RD-implementable, bounded lookahead | `GRAMMAR.md` §7 | `GRAMMAR.md` §1–§2 | token dumps; N1–N20 (M1/M2) | SPECIFIED |
| REQ-15 | IR def/use correct for arbitrary CFG | `HYDRO_IR.md` §5.1 | §5.1 algorithm | V1–V18 (M4) | SPECIFIED |
| REQ-16 | ABI complete incl. struct rule | `ABI.md` §2 | `ABI.md` §2.3 | §8 probes (M0/M5/M6) | SPECIFIED |
| REQ-17 | Allocator + println edges defined | `MEMORY_MODEL.md` §4.3 | `RUNTIME_AND_STDLIB.md` §2 | T1–T9; stdlib fixtures (M7/M8) | SPECIFIED |
| REQ-18 | Module model complete | `LANGUAGE_SPEC.md` §1 | `GRAMMAR.md` §6 | semantic/CLI fixtures (M3/M9) | SPECIFIED |

(`DECISION_LOG.md` §2 carries the same REQ-01…18 table; keep the two in sync
by amendment whenever either changes.)

## 4. Cross-document consistency checks performed (01.2 §13 list)

| Check | Result |
|---|---|
| README ↔ PRD | ✅ identity/status/roadmap aligned; map rows added |
| PRD ↔ LANGUAGE_SPEC | ✅ scope, deferrals, CLI agree |
| LANGUAGE_SPEC ↔ GRAMMAR | ✅ params immutable, module naming, const rules now in both |
| GRAMMAR ↔ AST | ✅ every production maps to an `ND_*` kind (`GRAMMAR.md` §5, `DATA_LAYOUT.md` §6.2) |
| AST ↔ DATA_LAYOUT | ✅ Node 64 B is the only AST representation |
| DATA_LAYOUT ↔ ARCHITECTURE | ✅ §9 sizes replaced by references; §4/§5 cross-refs fixed |
| ARCHITECTURE ↔ HYDRO_IR | ✅ opcode/terminator/verifier summaries updated to §4/§5 of IR doc |
| HYDRO_IR ↔ both backends (`ABI.md`) | ✅ §8 example consumes identical IR; struct rule in ABI §2.3 referenced by IR §4.4 |
| TYPE_SYSTEM ↔ MEMORY_MODEL | ✅ void 0/0, pointer validity, cast table shared |
| MEMORY_MODEL ↔ RUNTIME_AND_STDLIB | ✅ §4.3 edges cross-ref §2/§4; catalog consistent |
| ABI ↔ backend assumptions | ✅ no x86 register assumptions in AArch64 text (§2.2 independent) |
| IMPLEMENTATION_PLAN ↔ all specs | ✅ rewritten with uniform fields + dependency rule |
| TESTING_STRATEGY ↔ decisions | ✅ categories 1–14 cover REQ-01…18 |
| BENCHMARK_STRATEGY ↔ claims | ✅ no unsupported claim exists in any doc (grep-verified); prohibitions retained |
| DECISION_LOG ↔ changes | ✅ HYD-DEC-015…020 record every changed decision |

No unresolved P0 contradictions remain (acceptance criterion, §18 of the
Session 01.2 brief). Remaining P1-1 items are execution-verification gaps,
not contradictions (§5).

## 5. Remaining unresolved / deferred items (honest list)

| Item | Kind | Evidence required to close |
|---|---|---|
| P1-1: psABI/AAPCS64 full-text re-verification; Hydrolang 8-byte stack-slot deviation vs psABI C-interop | RESOLVED by M0 (Session 02): primary texts reviewed against `ABI.md` §2; M0 probes (§8 items 1–5, 7, 8, 10) passed on both x86-64 and AArch64, confirming register/stack/alignment rules and loader alignment; the recorded stack-slot deviation stands as a deliberate Hydrolang-to-Hydrolang rule. C-interop remains DEFERRED. | M0 execution evidence in `docs/M0_TOOLCHAIN_VALIDATION.md` and `tests/m0/` |
| M0 toolchain existence (as/ld/qemu) in any environment | RESOLVED by M0 (Session 02): native binutils 2.44 (x86-64) pre-existing; `binutils-aarch64-linux-gnu` 2.44 + `qemu-aarch64` 10.0.13 installed with explicit approval; M0 spike executed and passed on both targets. | `docs/M0_TOOLCHAIN_VALIDATION.md`, `tests/m0/` |
| Loader stack alignment at `_start` | Assumption (documented, probe defined) | M0 alignment probe (ABI §8 item 1) |
| Symbol hash capacity / intern-table geometry | Implementation parameters (abstract by design) | Recorded by amendment at M3 |
| Future keywords (`for`, `break`, …) currently usable as identifiers | Known compatibility risk, accepted for v0.1.0 | Reserve by decision before adding those features |
| Register-classified struct passing, general heap, generics, function pointers | DEFERRED (decided against for v0.1.0) | New decision entries post-v0.1.0 |

## 6. Session 01.2 verdict inputs

Acceptance criteria (§18 of brief) mapping: unjustified sizes — none remain
(`DATA_LAYOUT.md` §10 record); every normative structure laid out or marked
abstract; no left recursion (`GRAMMAR.md` §7 audit); precedence/newlines
fully defined; AST↔grammar consistent; IR CFG + def/use correct (§5.1);
CALL/ALLOCA complete; ABI independent per arch; memory coherent (§4.3);
runtime/stdlib boundaries explicit; roadmap dependencies match; every
requirement has a verification method (§3); no P0 contradictions (§4);
statuses honest (nothing VERIFIED/IMPLEMENTED).

## 7. Session 01.3 — Final audit and baseline freeze (2026-12-15)

Independent re-audit of the Session 01.2 baseline at commit `ef3723571c42afa407ca06d682964bb55ff925e6`
(HEAD of `main`, tree clean at audit start). Method: full re-read of
`DATA_LAYOUT.md`, `GRAMMAR.md`, `HYDRO_IR.md` and the 01.2 diff for the
remaining documents; scripted recalculation of every layout table
(offsets/alignments/overlaps), token-enum completeness (0..47), AST
kind completeness (1..34); targeted greps for stale references and
contradictions. Session 01.2's P0 repairs (P0-1…P0-10) were each
re-verified against the current text and **hold** — no regression found.
New findings from this audit (all corrected in-session except where noted):

| ID | Severity | Location | Finding | Correction |
|---|---|---|---|---|
| F-01.3-01 | P1 | `GRAMMAR.md` §1.5 | Self-contradiction: "`1i32` lexes as INT then IDENT → syntax error" vs "digit sequence followed by a letter is a lexical error" — two lexer implementers would diverge | Letter-after-number is a lexical error; malformed exponent (`1e`) likewise (§1.6) |
| F-01.3-02 | P1 | `GRAMMAR.md` §3.2 | Newline between condition/header and `{` unaddressed — determinate only by inference | Explicit syntax-error rows for condition→`{` and declaration-header→`{` |
| F-01.3-03 | P2 | `GRAMMAR.md` §6 vs `TYPE_SYSTEM.md` §2 | Const-expr "literals" implicitly included string literals, which the type system rejects as module constants | String literals explicitly excluded from constant expressions |
| F-01.3-04 | P2 | `DATA_LAYOUT.md` §4 | `line_count` referenced by invariants but not stored; sentinel-scan derivation is ambiguous for files ending in a newline (final empty line start == len == sentinel) | Offset 4 is now `line_count: u32` (HYD-DEC-021); size unchanged |
| F-01.3-05 | P2 | `HYDRO_IR.md` §4.2 | "integer type" operand class undefined for `CHAR`/`BOOL` | Explicit verifier-enforced operand classes (CHAR in unsigned set only; BOOL never arithmetic; CONST bool imm ∈ {0,1}) |
| F-01.3-06 | P2 | `MEMORY_MODEL.md` §4.3 | Undefined term "arena maximum chunk policy" | Clause removed; overflow defined by the growth round-up check |
| F-01.3-07 | P3 | `PRD.md`, `README.md`, `IMPLEMENTATION_PLAN.md` | Stale references (REQ-01…12; ABI §7 for verification plan now §8) | Updated |
| F-01.3-08 | P3 | `GRAMMAR.md` §1.3/§3.2/§5, `ABI.md` §2.1 | Stray `;`, vague "left/larger", callee stack-arg address unstated | Wording fixed (callee: first stack arg at `[rsp+8]`) |

### 7.1 Repository inventory at audit (Phase 0 evidence)

| Item | Actual state |
|---|---|
| Repository | `nguyen-coding/hydrolang` (origin github.com) |
| Branch | `main` |
| HEAD SHA | `ef3723571c42afa407ca06d682964bb55ff925e6` (Session 01.2) |
| Working tree | clean at start; spec edits only during 01.3 |
| Specification files | 16 in `docs/` (incl. DATA_LAYOUT, SPECIFICATION_AUDIT) + README/AGENTS/CONTRIBUTING |
| Implementation files | none (`.gitkeep` placeholders only) |
| Test infrastructure | none (`tests/README.md` only); no CI (`.github/` absent) |
| Toolchain in environment | **absent**: no `as`/`ld`/`gcc`/`clang`/`make`/`qemu-aarch64`/`readelf`; no WSL distro (Windows x64 host) |

### 7.2 Unresolved items carried forward (unchanged from §5)

- P1-1 (UNRESOLVED until M0): psABI/AAPCS64 full-text re-verification and
  the recorded Hydrolang stack-slot deviation — the spec is implementable
  as written for Hydrolang-to-Hydrolang calls; M0 closes this by execution.
- M0 execution itself: COMPLETE (Session 02) — toolchain installed with approval and all M0 probes passed on both targets.
- Deferred (decided, not blockers): register-classified structs, general
  heap, generics/function pointers, future-keyword reservation.

### 7.3 M0 readiness decision (Session 01.3)

**READY FOR M0 WITH DOCUMENTED NON-BLOCKING ISSUES**

Rationale: no P0 contradiction remains (all 01.2 P0 repairs re-verified;
01.3 findings were P1/P2 wording-and-edge defects, corrected above).
The one open technical item, P1-1, is precisely what M0 exists to resolve
and does not block *starting* M0. The environmental prerequisite
(approved toolchain installation) remains outstanding and is M0's own
first task, not a specification defect.