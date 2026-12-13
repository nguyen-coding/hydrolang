# Contributing to Hydrolang

Specification stage: the work items are documentation precision and, next,
milestone M0 (`docs/IMPLEMENTATION_PLAN.md`). There is no compiler to build
yet — do not add production code ahead of its milestone.

Rules that apply to every change:

1. **Docs first.** A behavior change amends the spec in `docs/` and adds a
   `DECISION_LOG.md` entry before (or with) any code.
2. **Assembly only** for production code; shell only for build/test
   orchestration. GNU `as` dialects per `docs/ABI.md` §1 — never NASM syntax.
3. **Never claim a test passed unless you ran it** in a named environment
   and recorded the result (`docs/TESTING_STRATEGY.md` §4).
4. **Status honesty:** SPECIFIED ≠ IMPLEMENTED ≠ VERIFIED. Never label a
   feature implemented because its spec exists.
5. **No performance claims** without `docs/BENCHMARK_STRATEGY.md` data.
6. One milestone at a time; a milestone is done only when its acceptance
   criteria in `docs/IMPLEMENTATION_PLAN.md` pass.

Current blocker: the development sandbox has no assembler/linker/binutils.
M0 needs tooling installed (with approval) before any Assembly can be
verified — see `docs/ABI.md` §8.
