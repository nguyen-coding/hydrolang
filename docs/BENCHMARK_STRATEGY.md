# Hydrolang — Benchmark and Lightweight-Design Strategy (Session 01.2 revision)

- **Purpose:** measurable lightweight goals; forbids unsupported claims.
- **Status:** SPECIFIED. No benchmark data exists yet (Sessions 01–01.2).
- **Claim rule:** no doc, README, or release note may claim Hydrolang is
  faster, smaller, or "the world's lightest language" (or synonyms) without
  a dataset satisfying §2 attached to the claim. Absence of data = no claim.

## 1. Metrics (exact measurement method per metric)

| Metric | Method (exact) | First measured |
|---|---|---|
| `hydro` binary size | `stat -c %s` (bytes) on the built `hydro`; recorded per host target | M1, recorded M10 |
| Generated executable size | `stat -c %s` on hello-world and on the largest e2e fixture, per target | M8 |
| Peak RSS (compile) | `/usr/bin/time -v` "Maximum resident set size" of `hydro build` on the reference corpus; if unavailable, `/proc/self/status` VmHWM sampled by the harness — method recorded either way | M10 |
| Peak RSS (run) | same `/usr/bin/time -v` method on the generated binary | M10 |
| Compile time | wall time of `hydro build` on reference corpus, terminal `date +%s%N` delta or `time`, median of ≥5 runs (first run discarded as warm-up) | M10 |
| Startup time | exec+exit wall time of hello-world (exit via `_start`), time-of-day delta around ≥5 runs, median + range | M8/M10 |
| Execution time / throughput | fixed workload: loop kernel summing 10^8 iterations + array pass (source checked into `tests/bench/`), median of ≥5 runs after 1 warm-up; report ops/sec and wall time | M10 |
| Allocation count | arena bump counter exposed in test builds (M7): total bytes bumped + alloc call count for a scripted workload | M7 |
| Runtime dependencies | `ldd` → must print "not a dynamic executable" for v0.1.0; `readelf -l` shows no `PT_INTERP` | M8 |

## 2. Fairness protocol

- Environment block recorded with every dataset: CPU model, RAM, OS/kernel,
  toolchain versions (`as --version`, `ld --version`), `hydro` commit,
  target triple, build flags.
- Comparators: equivalent algorithm in C compiled with `gcc -O2` (and Rust/
  Go **only if present in the environment**), each independently written to
  the same workload specification in `tests/bench/`. Same inputs, same
  machine, same run conditions for every binary in a comparison set.
  Optimization levels are stated per binary (`-O2` C vs Hydrolang's
  pass-through optimizer — the comparison is of *current* compilers, and
  must be described that way). Absent comparator → record "not measured",
  never estimate or transplant numbers from other machines/publications.
- Repetition: ≥5 measured runs per binary per metric, warm-up discarded,
  report **median and range** (never a single best run presented as typical).
- Correctness gate: a benchmark binary's output is verified against the
  workload's expected result before its timing is recorded. A faster wrong
  result is a failed benchmark, not a result.
- Optimization rule: correctness suites green first; a change that shrinks
  size/time but breaks a golden is rejected. No performance work before
  `BENCHMARK_STRATEGY` data identifies the cost (per `PRD.md` §6).

## 3. Budgets (targets, not claims — SPECIFIED)

Hello-world static executable ≤ 64 KiB per target; `hydro` itself has no
size budget in v0.1.0 (measure and record; revisit with data at M10).
Allocator/runtime linked code: only what is referenced (link-on-use).
These budgets are aspirations to verify at M8/M10, not results, and meeting
or missing them is reported as data, not marketing.