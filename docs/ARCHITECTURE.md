# Hydrolang — Compiler Architecture

## 1. Pipeline [Approved]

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
| `std/` | — | Assembled library builtins (per-arch, under `platform/`-style split) | Assembly only per §2.1 of the brief (e.g. `io.println` as a runtime-backed builtin). Hydrolang-source stdlib modules are **[Future]** and require an explicit decision, since they sit against the assembly-only rule |

Directory map (proposed structure, adapted): `compiler/{frontend,semantic,
ir,optimizer,backend/{x86_64,aarch64},driver}`, `runtime/`, `std/`,
`platform/`, `tests/`, `examples/`, `docs/`.

## 3. Hydro IR [Proposed v0.1.0 design]

- Module = list of functions + static data (string literals, globals).
- Function = typed signature + basic blocks. Each block: label, list of
  instructions, exactly one terminator (`br`, `cond_br`, `ret`).
- Instructions are three-address over **virtual registers** with explicit
  result types: `const`, `add/sub/mul/div/mod`, `icmp (eq/ne/lt/le/gt/ge,
  signed/unsigned/float)`, `fadd…`, `load/store` (with alignment),
  `call`, `alloca` (stack slot), `cast` (typed), `gep`-style pointer offset
  for arrays/structs with field offsets recorded from `TYPE_SYSTEM.md`.
- **Non-SSA for v0.1.0** (no φ-nodes): mutable virtual registers simplify
  the Assembly implementation. SSA is **[Future]** only if proven needed.
- IR contains no physical registers, syscall numbers, or target types;
  integer widths and float kinds only. Textual IR dump format is the
  golden-test surface for milestones M2–M4.
- Backend interface: `lower(hydro_ir_module, target) -> assembly_text` plus
  per-target data-layout queries (sizes/alignments) sourced from one
  shared layout table so both backends agree.

## 4. Source locations and diagnostics

Every token/AST node/IR instruction carries `SourceLoc { file_id: u32,
line: u32, col: u32 }` (byte offset optional **[Unresolved]**). Diagnostics
are emitted by the driver:
`file.hyd:LINE:COL: error: message`. First error stops the pipeline stage;
no partial executable is produced. Semantic errors are never recovered from
in v0.1.0 (no error recovery **[Proposed]** — keeps the Assembly parser small).

## 5. Error propagation and memory ownership (compiler-internal)

- Module functions return a status: `0` = ok, non-zero error code enum
  (shared header-less convention: codes documented per module in its
  assembly header comments), output via caller-provided pointers.
  No exceptions, no `setjmp`.
- Ownership: the **lexer arena** owns token text; the **AST arena** owns
  nodes (tokens referenced, not copied, after lexing); the **IR arena**
  owns IR nodes; the **backend** owns its output buffer until `as` consumes
  the temp file. Arenas are bump-allocated from one compiler heap region
  released wholesale at process exit (`MEMORY_MODEL.md` §6); stages never
  free individual nodes in v0.1.0. This is a deliberate simplicity/resource
  trade-off to be measured (compiler peak RSS, §6 of the plan) and revisited
  only with data.
- Symbol table: hash table in the semantic arena; string interning owned by
  the lexer arena. **[Proposed]** — capacities decided at implementation.

## 6. Register allocation (backend responsibility) [Proposed]

v0.1.0: naive allocation — virtual registers assigned to a fixed
caller-saved pool with stack spill slots, per-function frame layout computed
before code emission. No graph colouring in v0.1.0; the IR's explicit types
and terminators are designed so a better allocator can replace this without
IR changes. Both backends implement allocation independently.

## 7. ADRs

- **ADR-001:** GNU `as`/`ld` on both targets (only single-dialect option;
  NASM cannot target AArch64). See `ABI.md` §1.
- **ADR-002:** No libc in generated programs for v0.1.0; raw Linux syscalls
  via runtime `_start` (`ABI.md` §3).
- **ADR-003:** Non-SSA Hydro IR for v0.1.0 (§3).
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
