# Hydrolang — Benchmark and Lightweight-Design Strategy

- **Purpose:** measurable lightweight goals; forbids unsupported claims.
- **Status:** SPECIFIED (Session 01.1). No benchmark data exists yet.

## 1. Metrics (per `IMPLEMENTATION_PLAN.md` milestones where noted)

| Metric | Method | First measured |
|---|---|---|
| `hydro` binary size | `stat`/`size` on the binary | M1 (host), recorded M10 |
| Generated executable size | `stat` hello-world per target | M8 |
| Peak RSS (compile + run) | `/usr/bin/time -v` where available, else `/proc` sampling note | M10 |
| Startup / compile / execution time | median of ≥5 runs, same machine | M10 |
| Allocation count | arena bump counter exposed in test builds (M7) | M7 |
| Runtime dependencies | `ldd` → must print "not a dynamic executable" for v0.1.0 | M8 |

## 2. Fairness protocol

- Environment block recorded with every dataset: CPU model, OS/kernel,
  toolchain versions, build flags, target.
- Comparators: equivalent algorithm in C (`-O2`, independently written to
  the same specification) and Rust/Go **only if present**; absent comparator →
  record "not measured", never estimate or transplant numbers.
- Same inputs, ≥5 runs, report median + range; warm-up run discarded.
- Optimization rule: correctness suites green first; a change that shrinks
  size/time but breaks a golden is rejected. No "world's lightest" (or
  similar) claim may appear in any doc/README without a dataset satisfying
  this section attached.

## 3. Budgets (targets, not claims — SPECIFIED)

Hello-world static executable ≤ 64 KiB per target; `hydro` itself has no
size budget in v0.1.0 (measure and record; revisit with data at M10).
Allocator/runtime linked code: only what is referenced (link-on-use).
These budgets are aspirations to verify at M8/M10, not results.
