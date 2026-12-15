# AGENTS.md — hydrolang

## What this is

- Hydrolang: new native systems language (`.hyd` sources, `hydro` compiler,
  target `0.1.0-alpha`), x86-64 + AArch64 Linux ELF. **Specification stage
  only** — no compiler/runtime/stdlib code, tests, or build system exist yet.
  Specs live in `docs/` (`PRD.md` normative; `DECISION_LOG.md` HYD-DEC-001…020
  is the frozen decision record with requirements traceability; binary
  layouts in `DATA_LAYOUT.md`, cross-audit in `SPECIFICATION_AUDIT.md`;
  `IMPLEMENTATION_PLAN.md` holds milestones M0–M10). Read those before coding.

## Non-negotiable decisions (do not silently change)

- **Assembly only** for all production components (lexer, parser, AST,
  semantic/type checker, Hydro IR, optimizer, backends, driver, runtime,
  stdlib). No C/C++/Rust/Zig/Go/Python. Shell scripts only for build/test
  orchestration. GNU `as`/`ld` on both targets (ADR-001 in
  `docs/ARCHITECTURE.md`); generated programs have no libc dependency in
  v0.1.0 (raw Linux syscalls via runtime `_start`).
- **Explicit manual memory**, no GC, no hidden heap allocations in generated
  code. Frozen allocator = bump arena (`free` is a no-op under it;
  `arena_reset` reclaims — never assume `free` reclaims). Rules in
  `docs/MEMORY_MODEL.md`; types/layout/casts in `docs/TYPE_SYSTEM.md`;
  ABIs/syscall numbers/compat matrix/GNU-as dialects in `docs/ABI.md`;
  runtime-vs-stdlib boundary (`println` = Assembly stdlib call) in
  `docs/RUNTIME_AND_STDLIB.md`; IR format in `docs/HYDRO_IR.md` — backends
  must stay ABI-neutral at the IR level. Grammar/types/memory are FROZEN
  (Session 01.1); changing them needs a DECISION_LOG entry first.
- Pipeline: Source → Lexer → Parser → AST → Semantic/TypeChecker → Hydro IR
  → Optimizer (pass-through in v0.1.0) → per-arch backend → `as` → `ld` → ELF.

## Environment reality (verified Session 01 — re-check before trusting)

- Verified Session 01.2 (2026-12-15) on the Windows x64 host: **no
  assembler, linker, binutils, gcc, clang, or make on PATH**; no WSL distro
  installed (`wsl --list` empty). Git/python/node are present (tooling only).
  The Session 01 sandbox (Debian 13) was likewise toolchain-free.
  M0 (toolchain validation spike) is the gate for all implementation; do not
  claim any build/test result you did not actually execute, and do not
  install packages without explicit approval.
- There are **no established build/test/lint commands yet**. When M0/M1 land,
  record the exact commands (incl. how to run one test) here and in
  `README.md` after running them. Never commit `*.o`, `*.ali`, `*.elf`, or
  `build/` artifacts. Test layout: `docs/TESTING_STRATEGY.md`; benchmarks:
  `docs/BENCHMARK_STRATEGY.md` (no claim without its data).

## Working rules

- Inspect files before modifying; never overwrite/delete existing work
  without approval. Distinguish Implemented / Approved-spec / Proposed /
  Future (labels defined in `docs/PRD.md`) — never describe unimplemented
  features as done. Fix spec contradictions in `docs/` first, then code.
- One architecture-independent spec/IR; backends in
  `compiler/backend/x86_64/` and `compiler/backend/aarch64/` never share
  instruction-selection code. Small, independently testable milestones only
  (M0 first — see `docs/IMPLEMENTATION_PLAN.md` §7).
- No performance claims without the benchmark protocol in
  `docs/IMPLEMENTATION_PLAN.md` §6; correctness before optimization.
- Keep this file to verified, high-signal facts; replace stale sections
  rather than accumulating alongside them.
