# Hydrolang

**Lightweight by Nature. Powerful by Composition.**

Hydrolang is a lightweight systems/embedded/dataflow programming language:
statically and strongly typed, compiled to native machine code, with explicit
manual memory management (no garbage collector). Sources use the `.hyd`
extension; the compiler executable is `hydro`; projects are configured by
`hydro.toml`; targets are x86-64 and AArch64 (Linux ELF).

**Status: specification stage.** No compiler, runtime, or standard library
code exists yet (Session 01.2 repaired and cross-audited the specifications:
`docs/DATA_LAYOUT.md`, `docs/SPECIFICATION_AUDIT.md`). The first
implementation gate is toolchain validation (milestone M0 in
`docs/IMPLEMENTATION_PLAN.md`), COMPLETE in the cloud Linux validation
environment (Session 02.3); not transferable to the developer's Windows 10
machine (no toolchain installed there).

Production components (compiler, runtime, standard library) are written in
Assembly only, one backend per architecture, sharing a single
architecture-independent Hydro IR.

Documentation map (existing flat `docs/` layout preserved from Session 01;
numbered names from the Session 01.1 recommendation map onto these):

| Recommended | Actual |
|---|---|
| 00 overview / 01 PRD | `README.md` / `docs/PRD.md` |
| 02 language / 03 grammar / 04 types / 05 memory | `docs/LANGUAGE_SPEC.md`, `GRAMMAR.md`, `TYPE_SYSTEM.md`, `MEMORY_MODEL.md` |
| 06/07 ABI x86-64 + AArch64 | `docs/ABI.md` (§2 both, §5 matrix, §8 verification) |
| 08 architecture / 09 IR | `docs/ARCHITECTURE.md` / `docs/HYDRO_IR.md` |
| 10 runtime+stdlib | `docs/RUNTIME_AND_STDLIB.md` |
| data layouts | `docs/DATA_LAYOUT.md` |
| spec audit (01.2) | `docs/SPECIFICATION_AUDIT.md` |
| 11 plan / 12 testing / 13 benchmarks | `docs/IMPLEMENTATION_PLAN.md`, `TESTING_STRATEGY.md`, `BENCHMARK_STRATEGY.md` |
| 14 decisions / 15 glossary | `docs/DECISION_LOG.md`, `docs/GLOSSARY.md` |

See `docs/PRD.md` for approved decisions, `CONTRIBUTING.md` for change
rules, and `AGENTS.md` for agent working rules.
