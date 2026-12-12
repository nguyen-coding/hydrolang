# Hydrolang

**Lightweight by Nature. Powerful by Composition.**

Hydrolang is a lightweight systems/embedded/dataflow programming language:
statically and strongly typed, compiled to native machine code, with explicit
manual memory management (no garbage collector). Sources use the `.hyd`
extension; the compiler executable is `hydro`; targets are x86-64 and
AArch64 (Linux ELF).

**Status: specification stage.** No compiler, runtime, or standard library
code exists yet. The foundational specifications and the v0.1.0 roadmap are
in [`docs/`](docs/PRD.md); the first implementation gate is toolchain
validation (milestone M0 in `docs/IMPLEMENTATION_PLAN.md`), currently blocked
on an assembler/linker being installed in the development environment.

Production components (compiler, runtime, standard library) are written in
Assembly only, one backend per architecture, sharing a single
architecture-independent Hydro IR. See `docs/PRD.md` for the approved
architectural decisions and `AGENTS.md` for working rules.
