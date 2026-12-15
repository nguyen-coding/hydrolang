# Hydrolang — Product Requirements Document (PRD)

- **Purpose:** product identity, approved scope, and non-negotiable decisions.
- **Scope:** what Hydrolang is/is not for v0.1.0; detail lives in the spec docs.
- **Status:** DECIDED/SPECIFIED per `DECISION_LOG.md` (Session 01.1 freeze).
- **Verification:** traceability REQ-01…12 (`DECISION_LOG.md` §2).

Status taxonomy used in all specifications (Sessions 01.1–01.2; the
Session 01.2 brief's FROZEN = DECIDED here — a frozen decision record):
- **DECIDED** — frozen decision (see `DECISION_LOG.md` HYD-DEC-*).
- **SPECIFIED** — fully specified on paper, not yet implemented/verified.
- **PROPOSED** — candidate design; may change before its milestone.
- **UNRESOLVED** — open; do not implement against an assumption.
- **EXPERIMENTAL** — to be settled by a named experiment (e.g. M0).
- **IMPLEMENTED** — code exists. **VERIFIED** — tests executed with recorded evidence.
- **DEFERRED** — explicitly post-v0.1.0.
Legacy Session 01 labels map: `[DECIDED]`→DECIDED, `[Proposed]`→SPECIFIED
where frozen in 01.1, `[DEFERRED]`→DEFERRED, `[Unresolved]`→DECIDED/DEFERRED
per `DECISION_LOG.md`. SPECIFIED never implies IMPLEMENTED or VERIFIED.

## 1. Identity [DECIDED]

| Item | Value |
|---|---|
| Project | Hydrolang |
| Source extension | `.hyd` |
| Compiler executable | `hydro` |
| Project configuration | `hydro.toml` (`RUNTIME_AND_STDLIB.md` §5) |
| Current target version | `0.1.0-alpha` (target only — not reached; see §7) |
| Category | Lightweight Systems & Dataflow (dataflow/reactive are long-term characteristics — §4) |
| Typing | Static and strong |
| Compilation | Native machine code |
| Memory model | Explicit manual memory management, no garbage collector |
| Implementation language | Assembly only (production components) |
| CPU architectures | x86-64 and AArch64 |
| Slogan | "Lightweight by Nature. Powerful by Composition." |

Scientific inspiration is hydrogen: lightweight, essential, composable,
efficient, adaptable. Translated into engineering priorities [DECIDED]:
minimal compiler/runtime overhead, minimal executable size, efficient memory
use, explicit memory control, native compilation, modular architecture,
library-oriented development, predictable execution costs.

Hydrolang must **not** be marketed as "the world's lightest language" without
reproducible benchmark evidence (§6).

## 2. Problem and audience

Systems/embedded programmers who need dataflow and reactive composition
without the runtime weight of a GC, VM, or mandatory libc/LLVM dependency,
and who want predictable costs and explicit ownership of memory.

## 3. Non-negotiable architecture [DECIDED]

1. **Assembly-only production code.** Lexer, parser, AST, semantic analysis,
   type checker, Hydro IR, optimizer, native code generators, compiler
   driver, runtime, and standard libraries are written in Assembly.
   No C/C++/Rust/Zig/Go/Python or any other high-level language may implement
   these components. Shell scripts may be used for build orchestration only.
2. **Dual architecture.** x86-64 and AArch64 targets, one
   architecture-independent language spec and Hydro IR, independent native
   backends. Assembly is architecture-specific; no assumption that one
   architecture's assembly runs on the other.
3. **Explicit manual memory.** No GC. Support stack, static, and heap memory,
   pointers, allocator interfaces, explicit allocation/deallocation. No
   hidden heap allocations in generated code. Validity/lifetime/alignment/
   ownership rules are defined in `MEMORY_MODEL.md`.
4. **Native compilation.** Native machine code output. No mandatory VM, no
   mandatory bytecode interpreter, no mandatory LLVM dependency.
   Architecture-specific code generation plus native assemblers/linkers
   (see `ABI.md`/`ARCHITECTURE.md` for the GNU `as`/`ld` decision).

## 4. Language scope

Hybrid: systems + embedded + dataflow + reactive. Dataflow/reactive
capabilities are distinguishing goals, but **[Approved ordering]** the
foundational compiler is built first; dataflow/reactive features are
**[DEFERRED]** beyond v0.1.0.

### 4.1 v0.1.0 feature set [Approved target]

Variables, constants, primitive types, functions, calls, arithmetic,
boolean expressions, conditions, loops, structures, pointers, arrays,
modules, imports, exports, return values, basic error handling
(return-code propagation in v0.1.0; `Result<T>` DEFERRED — HYD-DEC-012).

### 4.2 Explicitly out of v0.1.0 [DEFERRED]

Classes/inheritance, generics, closures, garbage collection, exceptions,
unicode strings, multithreading, self-hosting bootstrap guarantees,
Windows/macOS targets (Linux ELF first; see `ABI.md`).

## 5. Types [Approved set, details in TYPE_SYSTEM.md]

`void`, `bool`, `char`, `i8/i16/i32/i64`, `u8/u16/u32/u64`, `f32/f64`,
`usize/isize`, pointers, fixed-size arrays, structures.
No implicit conversion between incompatible numeric types.

## 6. Performance requirements [Approved policy]

Performance claims require the measurement protocol in
`BENCHMARK_STRATEGY.md` (compiler/generated binary size, peak RSS,
startup/compile/execute time, allocation count, runtime dependencies,
equivalent algorithms and environments). Correctness precedes optimization:
no optimization work before the corresponding correctness tests exist.
Never manipulate benchmark results.

## 7. Honest status

- **Implemented:** nothing. No compiler, runtime, or library code exists.
- **Specified:** the documents in `docs/` (Session 01).
- **Project stage:** *Specification stage* (see final report §G).
  "0.1.0-alpha" is a target version label, not a claim of an alpha compiler.

## 8. Risks

- Assembly-only implementation cost: development speed and defect rate are
  dominated by hand-written assembler across two ISAs (mitigation: small
  modules, golden tests, one assembler dialect — `ARCHITECTURE.md`).
- Toolchain availability is currently a hard blocker in the Session 01
  sandbox (no assembler/linker/binutils installed); see `ARCHITECTURE.md`.
- Scope creep toward dataflow/reactive before the core compiler works.
