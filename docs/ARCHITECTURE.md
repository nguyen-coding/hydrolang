# Hydrolang — Compiler Architecture (Session 01.1 revision)

- **Purpose:** concrete module boundaries, data structures, and interfaces
  precise enough for two independent implementers to connect components.
- **Scope:** the `hydro` compiler, its toolchain integration, and the
  runtime/stdlib boundary (detail: `RUNTIME_AND_STDLIB.md`, `HYDRO_IR.md`).
- **Status:** SPECIFIED (HYD-DEC-013/014). Nothing implemented.
- **Verification:** per-component tests in §9; milestones M1–M10.

## 1. Pipeline [DECIDED]

```text
Source (.hyd)
  → Lexer → Parser → AST
  → Semantic Analyzer → Type Checker
  → Hydro IR → Optimizer
  → Backend (x86_64/ | aarch64/) → GNU as → GNU ld → Native Executable (ELF)
```

Generated assembly (.s) is assembled by GNU `as`; linking by GNU `ld`
(ADR-001, `ABI.md` §1). No LLVM, no VM, no bytecode interpreter in the
production path.

## 2. Module responsibilities and interfaces

All modules are production Assembly, assembled and linked into one `hydro`
executable. Every module exposes its entry points following the platform
ABI (`ABI.md`), with symbols prefixed `hydro_<module>_<fn>`
(e.g. `hydro_lexer_next`) to avoid collisions. Internal-only helpers stay
local (not `.globl`).

| Module | Input | Output | Responsibility |
|---|---|---|---|
| `compiler/driver/` | CLI args, file paths | exit status | Orchestrates pipeline; owns file reading and error reporting; target selection (`x86_64-linux`/`aarch64-linux`) |
| `compiler/frontend/` (lexer+parser) | source bytes | token stream, then AST | Lexical rules (`GRAMMAR.md` §1); recursive-descent parser; diagnostics with source locations |
| `compiler/semantic/` | AST | checked AST / symbol table | Name resolution, scopes, imports/exports, type checking (`TYPE_SYSTEM.md`) |
| `compiler/ir/` | checked AST | Hydro IR module (§3) | Lowering only; no target details |
| `compiler/optimizer/` | Hydro IR | Hydro IR | v0.1.0: identity/pass-through. Optimizations only after correctness tests + benchmarks exist |
| `compiler/backend/x86_64/` | Hydro IR | x86-64 GNU-as source | Instruction selection, register allocation, frame laying, syscalls (`ABI.md`) |
| `compiler/backend/aarch64/` | Hydro IR | AArch64 GNU-as source | Same, independently; never shares instruction-selection code with x86-64 |
| `runtime/` | — | `_start`, exit, write, alloc/free | Minimal no-libc runtime linked into **generated programs** |
| `std/` | — | Assembled library builtins (per-arch, under `platform/`-style split) | Assembly only (e.g. `io.println` = ordinary call to Assembly stdlib `std_io__println`, HYD-DEC-009). Hydrolang-source stdlib modules are **[DEFERRED]** (require a new decision vs the assembly-only rule) |

Directory map (proposed structure, adapted): `compiler/{frontend,semantic,
ir,optimizer,backend/{x86_64,aarch64},driver}`, `runtime/`, `std/`,
`platform/`, `tests/`, `examples/`, `docs/`.

## 3. Hydro IR [DECIDED — full spec in `HYDRO_IR.md`]

- Module = list of functions + static data (string literals, globals).
- Function = typed signature + basic blocks. Each block: label, list of
  instructions, exactly one terminator (`br`, `cond_br`, `ret`).
- Instructions are three-address over **virtual registers** with explicit
  result types (`HYDRO_IR.md` §4.2 is the normative opcode table):
  `const`, integer/float arithmetic, signed/unsigned/float/pointer
  comparisons, `load/store` (alignment derived from pointee type),
  `call` (full schema §4.4 there), `alloca` (stack slot, §4.3 there),
  `static_addr`, `cast`, byte-offset `gep`. Terminators live in the
  `BasicBlock` record, never as instructions (`HYDRO_IR.md` §4.1).
- **Non-SSA for v0.1.0** (no φ-nodes): mutable virtual registers simplify
  the Assembly implementation. SSA is **[DEFERRED]** only if proven needed.
- IR contains no physical registers, syscall numbers, or target types;
  integer widths and float kinds only. Textual IR dump format is the
  golden-test surface for milestones M2–M4.
- Backend interface: `lower(hydro_ir_module, target) -> assembly_text` plus
  per-target data-layout queries (sizes/alignments) sourced from one
  shared layout table so both backends agree.

## 4. Source locations and diagnostics

Every token/AST node/IR function carries `SourceLoc { file_id: u32,
line: u32, col: u32, byte_offset: u32 }` (16 bytes, `DATA_LAYOUT.md` §3)
**[DECIDED]**. Diagnostic records are `DATA_LAYOUT.md` §7.8. Diagnostics
are emitted by the driver:
`file.hyd:LINE:COL: error: message`. First error stops the pipeline stage;
no partial executable is produced. Semantic errors are never recovered from
in v0.1.0 (no error recovery **[SPECIFIED]** — keeps the Assembly parser small).

## 5. Error propagation and memory ownership (compiler-internal)

- Module functions return a status: `0` = ok, non-zero error code enum
  (shared header-less convention: codes documented per module in its
  assembly header comments), output via caller-provided pointers.
  No exceptions, no `setjmp`.
- Ownership: the **lexer arena** owns token text; the **AST arena** owns
  nodes (tokens referenced, not copied, after lexing); the **IR arena**
  owns IR nodes; the **backend** owns its output buffer until `as` consumes
  the temp file. Arenas are bump-allocated from one compiler heap region
  released wholesale at process exit (`MEMORY_MODEL.md` §7); stages never
  free individual nodes in v0.1.0. This is a deliberate simplicity/resource
  trade-off to be measured (compiler peak RSS, `BENCHMARK_STRATEGY.md`) and revisited
  only with data.
- Symbol table: hash table in the semantic arena; string interning owned by
  the lexer arena. **[SPECIFIED]** — capacities decided at implementation.

## 6. Register allocation (backend responsibility) [SPECIFIED]

v0.1.0: naive allocation — virtual registers assigned to a fixed
caller-saved pool with stack spill slots, per-function frame layout computed
before code emission. No graph colouring in v0.1.0; the IR's explicit types
and terminators are designed so a better allocator can replace this without
IR changes. Both backends implement allocation independently. Backends must
accept **any** verifier-valid module (`HYDRO_IR.md` §5), including vregs
redefined across blocks and unreachable blocks — emission discipline
(fresh temps, slot locals) is a property of the v0.1.0 emitter, not a
backend precondition.

## 7. ADRs

- **ADR-001 → HYD-DEC-003:** GNU `as`/`ld` on both targets, static non-PIE,
  `.intel_syntax noprefix` on x86-64 (only single-dialect option; NASM
  cannot target AArch64). See `ABI.md` §1/§6.
- **ADR-002 → HYD-DEC-003:** No libc in generated programs for v0.1.0; raw
  Linux syscalls via runtime `_start` (`ABI.md` §3).
- **ADR-003 → HYD-DEC-013:** Non-SSA Hydro IR for v0.1.0 (`HYDRO_IR.md`).
- Environment caveat: **no assembler/linker existed in the Session 01
  sandbox**, so ADR-001/002 are decisions on paper, unverified by execution.
  M0 closes this gap.

## 8. Conflicts resolved in Session 01

- Old `.gitignore` Ada artifacts (`*.ali`) vs Assembly-only decision:
  Assembly supersedes; `*.ali` retained harmlessly, artifacts now are
  `*.o`, generated `.s`, and executables (see updated `.gitignore`).
- brief examples (no semicolons) vs grammar: newline-as-terminator
  (`GRAMMAR.md` §1) — flagged as the highest-risk lexical decision.
- brief `io.println` vs `std.io` import: alias = last segment
  (`LANGUAGE_SPEC.md` §1).

## 9. Per-component specification [DECIDED — HYD-DEC-014]

For each component: Responsibility / Input → Output / Internal structures /
Errors & locations / Tests / Completion. All components: status-return
convention §5, `SourceLoc` on every node (§4), Assembly per arch split,
tests per `TESTING_STRATEGY.md`.

| Component | Responsibility · I/O · Structures | Errors | Tests · Completion |
|---|---|---|---|
| Source manager (`frontend/source.s`) | Read file, own buffer+lines table; `path → SourceFile{id, buf, len, line_starts[]}` | IO error (driver level) | M1: reads fixtures incl. CRLF/empty; done when lexer consumes it |
| Lexer (`frontend/lexer.s`) | `GRAMMAR.md` §1; `Token` 32 B (`DATA_LAYOUT.md` §5), `LexerState` 48 B (§7.1) incl. bracket depth + 2-token lookahead; NEWLINE suppression is lexer-applied (`GRAMMAR.md` §1.2) | lexical error w/ loc, first error aborts | M1 token-dump goldens; all literal/comment/escape/newline cases |
| Parser (`frontend/parser.s`) | Recursive descent, 1-token lookahead; AST nodes below | syntax error w/ loc, no recovery (HYD-DEC-004) | M2 AST-dump goldens + invalid fixtures |
| AST (`frontend/ast.s`) | Arena nodes: linked-tree `Node` 64 B (`DATA_LAYOUT.md` §6: `first_child`/`next_sibling` lists, `str_id` interning, `imm` payload); module root is `ND_MODULE` (§7.2 there) | — (owned by parser arena) | M2 dumps stable |
| Semantic + type checker (`semantic/`) | `Scope` 32 B / `Symbol` 56 B (`DATA_LAYOUT.md` §7.3–7.4); `TypeDesc` 48 B interned types + `StructDesc`/`StructField` (§7.5–7.6); imports/exports, struct layout computation, exact-type rules | semantic/type error w/ loc | M3 pos/neg fixtures; layout table frozen |
| Hydro IR (`ir/`) | `HYDRO_IR.md` structures (§3 there: Instr 32 B, BasicBlock 64 B, IRFunction/IRModule 64 B) + §5 verifier with definite-assignment analysis (§5.1 there) | IR validation failure = internal error | M4 IR-dump goldens + verifier fixtures V1–V18 |
| Optimizer (`optimizer/`) | Identity in v0.1.0; pass interface = `fn(ir_module*) -> status`, individually toggleable | pass must preserve verifier rules | M9: pass-through proven by unchanged goldens |
| Backend interface (`backend/common` spec only) | `lower(ir, target) -> asm_text`; shared *specification* (this doc + `HYDRO_IR.md`), **zero shared code** between arch backends | backend error w/ IR loc | M5/M6 parity fixtures |
| x86-64 backend (`backend/x86_64/`) | SysV lowering, naive regalloc (caller-saved pool + spill slots), frame layout, `.intel_syntax noprefix` emission | — | M5 exit-code fixtures; `add(40,2)=42` |
| AArch64 backend (`backend/aarch64/`) | AAPCS64 lowering, independent regalloc/frames | — | M6 same fixtures under qemu |
| RegAlloc (×2, in each backend) | VReg→physreg/spill assignment computed pre-emission; frame size/alignment from `ABI.md` §2 | spill exhaustion = internal error | M5/M6 call-heavy fixtures |
| Toolchain/driver (`driver/`) | CLI (`LANGUAGE_SPEC.md` §6), `hydro.toml` subset parser, invokes `as`/`ld` via fork/exec, owns temp `.s` files, diagnostics format | CLI/IO errors → usage + exit≠0 | M9 CLI tests; M10 e2e |
| Runtime (`runtime/`, per-arch) | `_start`, exit, arena allocator (`RUNTIME_AND_STDLIB.md` §4) | alloc fail → `null` | M0/M7 native tests |

Dependencies flow strictly downward (driver → frontend → semantic → IR →
optimizer → backend → toolchain); runtime/stdlib Assembly is linked into
*generated* programs, never into `hydro` itself except `_start`-independent
helpers the compiler's own arena reuses (compiler arena is driver-internal).

## 10. Optimization pass ordering [DECIDED]

v0.1.0: single identity pass. Post-v0.1.0 ordering rule (for future passes):
constant folding → dead-code elimination → copy propagation, each followed
by IR verification; a pass that changes golden output requires reviewed
fixture updates. No pass runs in a release build without its own tests +
benchmark evidence (`BENCHMARK_STRATEGY.md`).
