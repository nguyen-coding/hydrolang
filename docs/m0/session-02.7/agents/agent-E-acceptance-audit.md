# Hydrolang M0 — Session 02.7 Agent E Acceptance Audit

**Role:** Agent E — independent acceptance and documentation auditor, Hydrolang M0 closure (Session 02.7).
**Repository:** /data/home/hydrolang (https://github.com/nguyen-coding/hydrolang.git)
**Branch:** `main` (only local branch; `remotes/origin/HEAD -> origin/main`)
**Current final commit SHA:** `b78567a2347c6535c45316744af6f619687849f7` (Session 02.6: "record CI run 52303508797 for final commit 3800edf")
**HEAD matches expected baseline:** YES (per Session 02.7 baseline audit, SESSION_02_7_BASELINE_AUDIT.md §1)
**Tracked working tree:** clean relative to HEAD (only untracked runtime/build artifacts; no tracked-file modifications, no staged changes)
**Validation environment:** Linux `instabox-clever-otter-6974`, kernel 6.18.60-instabox, x86_64 cloud VM (NOT the developer's Windows 10 host). Toolchain present: GNU binutils 2.44 (native x86-64 `as`/`ld`/`readelf`/`nm`/`objdump`), `binutils-aarch64-linux-gnu` 2.44 cross tools, `qemu-aarch64` 10.0.13. Bash 5.x, git, python3 present.
**Report basis:** read-only audit + re-execution. No tracked source files were modified. No results fabricated; no agent identities invented; no Session 02.4/02.5/02.6 claims re-used as evidence for this HEAD.

---

## 1. Assigned responsibility

Act as Agent E, the independent acceptance and documentation auditor for Hydrolang M0 closure, and produce a signed independent report covering: (1) assigned responsibility, (2) files actually inspected, (3) commands actually executed, (4) tests actually executed, (5) verified findings, (6) severity, (7) required fixes, (8) remaining uncertainty, (9) independent conclusion.

Mandatory Session 02.7 closure conditions to judge against (from the Session 02.7 prompt):
- baseline audit (done by others; I re-verified it by re-execution)
- 5 subagent reports + final independent review (this report is Agent E's; the other four are NOT present in the repo — see §5)
- `tests/m0/test_inventory.tsv` (authoritative test inventory)
- framework integrity report
- ELF adversarial report
- final acceptance report
- 18 ELF adversarial categories per architecture (x86-64 AND AArch64)
- 18 framework fault-injection categories
- fail-closed result classifier
- `run_all.sh` as authoritative entrypoint (inventory validation, negative + fault-injection suites, per-arch reconciliation, reports, fail on BLOCKED/SKIPPED mandatory)
- `run_reloc.sh` using exact relocation names
- documentation reconciliation (M0_TOOLCHAIN_VALIDATION.md, ABI.md, SPECIFICATION_AUDIT.md, DECISION_LOG.md, AGENTS.md, tests/m0/README.md, CI provenance .github/workflows/m0.yml)
- two clean runs
- CI on exact final HEAD
- commit and push

What I did NOT do (scope limits): I did not implement any fixes, I did not write any of the other four subagent reports, I did not trigger or inspect GitHub Actions for this HEAD, and I did not touch the developer's Windows 10 machine.

---

## 2. Files actually inspected

| File | How inspected | What it confirmed |
|---|---|---|
| `AGENTS.md` | read in full | Specification stage only; assembly-only production; GNU as/ld; M0 gate; environment reality notes (Session 01: no toolchain on Windows host/Debian sandbox — historical, does not describe this cloud Linux host which HAS the toolchain) |
| `tests/m0/README.md` | read in full | Test ID catalog (X64-01..07, ARM64-01..07, RELOC-X64-01..05, RELOC-ARM64-01..05), run instructions, scope note (M0 = toolchain/ABI only; not transferable to Windows 10) |
| `tests/m0/scripts/run_all.sh` | read (62 lines) + executed ×2 | Central entrypoint; runs exactly 3 suites (x86-64, aarch64, reloc); no inventory validation, no negative/fault-injection suites, no reports, no per-arch reconciliation |
| `tests/m0/scripts/run_x86_64.sh` | read (358 lines) + executed | X64-01..07 (11 tests incl. 5 X64-06 sub-probes + X64-07); argument-driven validate_executable mode present; strict ELF contract |
| `tests/m0/scripts/run_aarch64.sh` | read (360 lines) + executed | ARM64-01..07 (11 tests); cross as/ld + qemu-aarch64; argument-driven validate_executable mode present |
| `tests/m0/scripts/run_reloc.sh` | read (356 lines) + executed | RELOC-X64-01..05 + RELOC-ARM64-01..05; exact relocation names via `readelf -r -W` (R_X86_64_PLT32, R_X86_64_32S, R_AARCH64_CALL26, R_AARCH64_ADR_PREL_PG_HI21, R_AARCH64_ADD_ABS_LO12_NC); undefined-symbol handling (as ok + U symbol + ld fails + diag names symbol) |
| `tests/m0/scripts/negative_tests.sh` | read (331 lines) + executed + judge() demo | 28 scenarios; `judge()` at lines 61-74 is fail-open (demonstrated: `judge 0 ""` → PASS, `judge 0 "noise"` → PASS); end-to-end invocation of real harness scripts for malformed ELF (x86-64 only), PATH restrictions, relocation faults |
| `.github/workflows/m0.yml` | read (65 lines) | CI on push/PR to main; installs binutils-aarch64-linux-gnu + qemu-user; bash -n; run_all.sh; negative_tests.sh; logs on failure |
| `docs/M0_TOOLCHAIN_VALIDATION.md` | read in full (409 lines) | Claims "M0 COMPLETE", CI run ID 52303508797 for commit `3800edf` (NOT current HEAD b78567a), "Negative testing PASS (28/28 scenarios)" for BOTH x86-64 and AArch64 (§13 row), "Sub-agent review (A–E) completed" (§14) — all pre-02.7 / stale relative to this HEAD; §10 says "15 mandatory scenarios" while the script runs 28 (internal inconsistency) |
| `docs/SPECIFICATION_AUDIT.md` | read in full (189 lines) | Session 01.2/01.3 cross-document audit; §7 traces P1-1 closure to M0 probes on both targets (positive probes only — reproduced true by me); no Session 02.7 adversarial/inventory/fault-injection coverage |
| `docs/ABI.md` | read relevant sections (§2, §3, §8 references) | psABI/AAPCS64 scalar rules, syscall numbers; referenced by M0 docs as probe basis |
| `docs/DECISION_LOG.md` | read | HYD-DEC-001…020 frozen decision record; grammar/types/memory FROZEN per Session 01.1 (changes need a DECISION_LOG entry) |
| `docs/m0/session-02.7/SESSION_02_7_BASELINE_AUDIT.md` | read (173 lines) | Authoritative Session 02.7 baseline audit (untracked working-tree file, NOT part of HEAD b78567a); defects D-1…D-6; acceptance-gap checklist — all gaps open at baseline |
| `SESSION_02_4_FINAL_REPORT.md` | read §A–§C, §16 excerpt (untracked artifact from an OLDER session) | Describes Session 02.4 closure on baseline `dfb8504`/start `94d395c`, CI run 52117650115 for commit `4d528ea`, sub-agents A–E "completed" — STALE relative to current HEAD b78567a; NOT used as acceptance evidence for this HEAD |
| `subagents/dispatch_receipts/5e94f5de7968d4c4cf6d180705f0c2dd.json` | read | Dispatch receipt `deleg_2ba0d48b` for "test-framework integrity specialist (Agent D)", state admitted — evidence a dispatch occurred; the Agent D report artifact (`docs/m0/session-02.7/agents/agent-D-framework-integrity.md`) subsequently appeared in the working tree (untracked, NOT part of HEAD b78567a) and was read in full |
| `docs/m0/session-02.7/` | directory listing | `SESSION_02_7_BASELINE_AUDIT.md` (authoritative baseline) + `agents/agent-D-framework-integrity.md` (Agent D test-framework integrity report, working tree only — untracked, NOT part of HEAD b78567a) + `agents/agent-E-acceptance-audit.md` (this report, committed in 6885613); no `test_inventory.tsv`, no separate framework-integrity/ELF-adversarial/final-acceptance reports beyond Agent D's and this one; Agents A–C reports absent |

Files NOT present (required by Session 02.7, confirmed absent):
- `tests/m0/test_inventory.tsv` — absent
- Agent subagent reports A, B, C — no artifacts found anywhere in the repo
- `docs/m0/session-02.7/agents/agent-D-framework-integrity.md` — PRESENT as an untracked working-tree file (Agent D, test-framework integrity, real execution evidence); NOT part of HEAD b78567a and not included in commit 6885613 (Agent D's artifact to commit; I have not committed another agent's file)
- `docs/m0/session-02.7/agents/agent-E-acceptance-audit.md` — PRESENT, committed in 6885613 (this report)
- Any CI artifact/run record for commit `b78567a...` — none in repo or CI config

---

## 3. Commands actually executed

All executed in /data/home/hydrolang on the cloud Linux x86_64 host; outputs captured to `cache/scratch/audit/` (run-all.log, run-all-2.log, run-all.diff, negative.log, negative-2.log, bash-n.log). These are scratch files, not committed.

| # | Command | Result |
|---|---|---|
| 1 | `git status --short --branch; git log --oneline -5; git remote -v` | Branch `main`, HEAD `b78567a2347c6535c45316744af6f619687849f7`, clean tracked tree, origin remote present |
| 2 | `git rev-parse HEAD; git branch --show-current` | `b78567a2347c6535c45316744af6f619687849f7`, `main` |
| 3 | `for f in tests/m0/scripts/*.sh; do bash -n "$f"; done` | All 5 scripts pass `bash -n` |
| 4 | Tool presence check for `as ld readelf nm objdump objcopy strip dd aarch64-linux-gnu-* qemu-aarch64 grep sed mktemp` | All present; `as`/`ld` GNU binutils 2.44; `qemu-aarch64` 10.0.13 (Debian 1:10.0.13+ds-0+deb13u1) |
| 5 | `bash tests/m0/scripts/run_all.sh > cache/scratch/audit/run-all.log 2>&1` | exit 0 — see §4 counts |
| 6 | `bash tests/m0/scripts/run_all.sh > cache/scratch/audit/run-all-2.log 2>&1` (2nd clean run) | exit 0; `diff run-all.log run-all-2.log` → byte-identical (deterministic) |
| 7 | `bash tests/m0/scripts/negative_tests.sh > cache/scratch/audit/negative.log 2>&1` | exit 0 — see §4 counts |
| 8 | `bash tests/m0/scripts/negative_tests.sh > cache/scratch/audit/negative-2.log 2>&1` (2nd clean run) | exit 0; output differs only in `mktemp` temp-dir path names (expected, non-deterministic temp dirs) |
| 9 | Inline `judge()` demo extracted from negative_tests.sh lines 61-74: `judge 0 ""`, `judge 0 "unrelated noise"`, `judge 1 "BLOCKED: ..."` | → PASS, PASS, BLOCKED (fail-open demonstrated: rc=0 with empty or unrelated output classifies PASS) |

No GitHub Actions commands were run (no credentials/token in this environment; this is not a GitHub-hosted runner; `gh` not established as an approved path). No package installation was performed (AGENTS.md: no installs without explicit approval).

---

## 4. Tests actually executed

Real execution results (captured in the log files above; not re-typed from any document):

**`run_all.sh` (3 suites) — run #1 and run #2, both exit 0:**

| Suite | Architecture | Mode | PASS | FAIL | BLOCKED | SKIPPED | Suite result |
|---|---|---|---|---|---|---|---|
| run_x86_64.sh | x86-64 | native (System V AMD64) | 11 | 0 | 0 | 0 | PASS (exit 0) |
| run_aarch64.sh | AArch64 | cross + QEMU user-mode | 11 | 0 | 0 | 0 | PASS (exit 0) |
| run_reloc.sh | both | cross/native + QEMU | 10 | 0 | 0 | 0 | PASS (exit 0) |
| **TOTAL** | | | **32** | **0** | **0** | **0** | **ALL PASS, exit 0** |

Breakdown: x86-64 X64-01..X64-07 (X64-06 = 5 ABI sub-probes: arg-ret, stack, callee_saved, align, trunc) + X64-07 = 11. AArch64 ARM64-01..ARM64-07 = 11. Relocation RELOC-X64-01..05 + RELOC-ARM64-01..05 = 10.

**`negative_tests.sh` — run #1 and run #2, both exit 0:**

| Category | PASS | FAIL | BLOCKED | SKIPPED | Total |
|---|---|---|---|---|---|
| 28 recorded scenarios (1–26 incl. 7-ctrl and 7b) | 28 | 0 | 0 | 0 | 28 |

Key execution evidence: malformed-ELF cases 7/7b/8/9/10/11/12/13 (bad class, big endian, wrong machine, wrong type, missing _start, entry mismatch, missing .text, unexpected interpreter) all FAIL/exit 1 via the real `run_x86_64.sh` argument-driven mode on x86-64; missing-tool scenarios 1–6 → BLOCKED; control executable → PASS; undefined-symbol sub-test (RELOC default fixtures) → PASS with diag-names-symbol enforced; diagnostic fault injection (fakeld) → FAIL; repeat determinism → PASS; portability from /tmp → PASS.

**Executed per environment type (distinction required by Session 02.7):**
- Native x86-64 Linux: REAL — x86-64 binaries executed directly on this CPU (exit 42 / 44 observed).
- AArch64 cross-compilation: REAL — `aarch64-linux-gnu-as`/`ld` produced ELF64/AArch64 objects/executables; inspected with `aarch64-linux-gnu-readelf`/`nm`/`objdump`.
- AArch64 QEMU user-mode: REAL — `qemu-aarch64` executed AArch64 binaries (exit 42 / 44 observed).
- Native AArch64 execution: NOT claimed, NOT performed (no AArch64 host).
- Windows 10 host readiness: NOT claimed, NOT verifiable from this cloud Linux environment (per AGENTS.md / M0_TOOLCHAIN_VALIDATION.md §2, the Windows host has no assembler/linker/binutils on PATH and no WSL distro).

**Unexecuted (mandatory Session 02.7 matrix, suites do not exist yet):**
- 18 ELF adversarial categories × x86-64: 0 executed as a formal category suite (8 malformed-ELF x86-64 cases exist inside negative_tests.sh; they are not the 18-category ELF adversarial matrix)
- 18 ELF adversarial categories × AArch64: 0 executed
- 18 framework fault-injection categories: 0 executed as a dedicated suite (negative_tests.sh tests 24–26 exercise `judge()` with fabricated values in isolation, not end-to-end through the real runners)

**Mandatory test count:** cannot be stated exactly because `tests/m0/test_inventory.tsv` does not exist (required fix F-E-04). Implemented-but-unregistered counts: 32 positive + 28 negative = 60 executed; required-but-missing: 36 ELF adversarial category tests + 18 fault-injection tests.

---

## 5. Verified findings

### Positive (genuinely green on this environment)

- F-E-POS-1: All 32 mandatory positive M0 tests PASS, 0 FAIL, 0 BLOCKED, 0 SKIPPED; `run_all.sh` exit 0; reproducible across two clean, byte-identical runs. Verified by me, not inherited from any document.
- F-E-POS-2: `negative_tests.sh` 28/28 PASS, exit 0, twice. The harness scripts DO invoke the real runners end-to-end for the scenarios they cover (malformed ELF, missing tools, relocation faults).
- F-E-POS-3: `run_reloc.sh` uses exact relocation names via `readelf -r -W` and the execution output confirms `R_X86_64_PLT32`, `R_X86_64_32S`, `R_AARCH64_CALL26`, `R_AARCH64_ADR_PREL_PG_HI21`, `R_AARCH64_ADD_ABS_LO12_NC`. The "exact relocation names" condition is satisfied for the existing relocation suite.
- F-E-POS-4: All AArch64 evidence is honestly labelled cross + QEMU; nowhere did any executed command or output claim native AArch64 execution.
- F-E-POS-5: The Session 02.7 baseline audit (SESSION_02_7_BASELINE_AUDIT.md) correctly describes the baseline state I re-verified (defects D-1…D-6 all still present).

### Defects / gaps (block acceptance)

**F-E-01 (P0) — Fail-closed classifier violated: `judge()` in `negative_tests.sh` lines 61-74.**
Evidence: code read; demonstrated by execution: `judge 0 ""` → PASS, `judge 0 "unrelated noise"` → PASS. PASS requires only rc==0 AND output lacking `FAIL:`/`Result       : FAIL`. Missing execution record, missing artifact, missing diagnostic, empty output, or unrelated output with rc=0 all classify PASS. This directly contradicts the fail-closed requirement (PASS must require all required evidence to be present). Note: none of the currently executed negative scenarios happen to trigger the fail-open path (all failing cases print FAIL and exit nonzero), so the defect is a design hazard rather than an observed false PASS in this run — but it is live in the classifier itself and will false-PASS any future case that exits 0 silently.

**F-E-02 (P0) — ELF adversarial coverage incomplete: 8 of 18 categories, x86-64 only.**
`negative_tests.sh` malformed-ELF cases (7, 7b, 8, 9, 10, 11, 12, 13) run only through `run_x86_64.sh` argument mode. Zero AArch64 adversarial ELF execution. Required: 18 categories per architecture (36 total), executed on x86-64 native AND AArch64 cross+QEMU. Missing categories per the baseline audit's mapping (ELF-11 no PT_LOAD, ELF-12 no executable PT_LOAD, ELF-13 entry outside LOAD, ELF-15 PT_DYNAMIC, ELF-16 truncated header, ELF-17 truncated phdr, ELF-18 symbol table/_start, plus ELF-03 ELF32/ELF-04 endian/ELF-05 machine/ELF-06 type coverage that exists only for x86-64).

**F-E-03 (P0) — No framework fault-injection suite; 18 categories not implemented.**
The 26/28 negative scenarios include PATH restrictions and injected faults, but they are not the mandated 18-category framework fault-injection matrix, and tests 24–26 call `judge()` with fabricated `(rc, out)` pairs in isolation — they test the classifier, not the runner end-to-end. No scenario injects a controlled failure through the real `run_x86_64.sh`/`run_aarch64.sh`/`run_reloc.sh`/`run_all.sh` path and verifies the real runner classifies it (the baseline audit's D-3; the judge() demo shows why isolation testing is insufficient).

**F-E-04 (P0) — No authoritative test inventory.**
`tests/m0/test_inventory.tsv` absent. No registry of test IDs, architectures, suites, expected classifications, mandatory flags, or execution records. `run_all.sh` cannot validate inventory, detect missing/duplicate IDs, or reconcile declared vs actual counts → mandatory test count cannot be stated exactly.

**F-E-05 (P1) — Central runner not authoritative.**
`run_all.sh` runs only 3 suites; does not run negative/adversarial or fault-injection suites, does not validate the inventory (none exists), does not produce machine-readable + human-readable reports, does not fail on BLOCKED/SKIPPED mandatory tests, no per-arch reconciliation.

**F-E-06 (P1) — Documentation inconsistent with current HEAD and reality.**
- `docs/M0_TOOLCHAIN_VALIDATION.md`: header "Status: COMPLETE (Session 02.2 closure, hardened and re-validated in Session 02.4)"; §1 "M0 COMPLETE — all mandatory acceptance conditions satisfied"; §13 CI row cites GitHub Actions run ID 52303508797 for commit `3800edf` — NOT current HEAD `b78567a`; §14/§H claim sub-agent reviews (A–E) and adversarial review (E) "completed" — those are Session 02.4-era reports, not Session 02.7 artifacts (none exist in the repo); §10 says "15 mandatory scenarios" while `negative_tests.sh` runs 28; §13 negative-testing row claims "PASS (28/28 scenarios)" for BOTH x86-64 and AArch64, but adversarial ELF execution is x86-64 only (F-E-02). The doc must be reconciled to: current HEAD, absence of any CI run for b78567a, counts by suite/architecture, missing mandatory coverage, and final acceptance status (NOT accepted).
- `SESSION_02_4_FINAL_REPORT.md` (untracked, older session): describes CI run 52117650115 for commit `4d528ea` and sub-agents A–E "completed" — stale relative to this HEAD; must not be cited as evidence for b78567a.
- No evidence found that `docs/ABI.md`, `docs/SPECIFICATION_AUDIT.md`, `docs/DECISION_LOG.md`, `AGENTS.md`, or `tests/m0/README.md` were updated for Session 02.7 requirements (inventory, 18+18 categories, fail-closed classifier, CI-on-exact-HEAD).

**F-E-07 (P2/informational, blocks the "CI on exact final HEAD" condition) — No CI run exists for HEAD `b78567a`.**
Last recorded CI run: `52303508797` for commit `3800edf` (HEAD's parent, recorded in the b78567a commit message itself). GitHub Actions workflow exists and would run on push, but no run for b78567a has been obtained; this cloud environment has no GitHub token and cannot trigger/inspect GitHub Actions. This condition is unsatisfied, not failed — it requires an actual push and a recorded run ID.

### Corroborating independent report — Agent D (test-framework integrity)
Agent D's report (`docs/m0/session-02.7/agents/agent-D-framework-integrity.md`, working tree only — untracked, NOT part of HEAD b78567a) independently re-executed the real runners and confirms F-E-01/F-E-02/F-E-04/F-E-05/F-E-06: fail-open `judge()` proven via verbatim classifier probes (exit 0 + empty output → PASS; exit 0 + unrelated output → PASS; `BLOCKED` logged with rc=0 → PASS); zero AArch64 adversarial ELF tests (architecture masking); missing execution records and count mismatches undetectable without an inventory; `run_all.sh` detects failure but coarsely (only the last failing suite's rc survives in `OVERALL_RC`); `docs/M0_TOOLCHAIN_VALIDATION.md` "M0 COMPLETE"/"28/28" claims misstate coverage. Agent D additionally observed an undeclared-prerequisite gap: `cat` (run_x86_64 L300, run_aarch64 L302) and `mkdir` (run_reloc L89) are used but absent from every `check_tool()` and from `make_tooldir()`, so PATH restriction can fail mid-suite with cryptic `cat`/`mkdir: command not found` errors — misleading diagnosis, not false-PASS (verified in Agent D's F6). Stale pre-built `.o`/executables exist in fixture dirs but are not consumed (isolated `*.s`-only rebuild, cleaned on exit) — latent risk only.

**F-E-08 (P2) — Undeclared `cat`/`mkdir` prerequisites.** Confirmed by Agent D's real-path F6 (missing `aarch64-linux-gnu-as` via PATH → `run_all.sh` exit 1 with `mkdir: command not found` masking as "cannot copy x86-64 fixtures"). Add `check_tool "cat"`/`check_tool "mkdir"` where used and include them in `make_tooldir()`, or remove the dependencies (`$(< file)` instead of `cat`; portable mkdir equivalent).

**Other observations (not defects):**
- Untracked built artifacts exist under `tests/m0/x86_64/*.o` and `tests/m0/aarch64/*.o` plus built binaries — per AGENTS.md these must NOT be committed; they were not committed and were not used as evidence (all runs rebuilt into isolated temp dirs).
- Dispatch receipt `subagents/dispatch_receipts/5e94f5de...json` (deleg_2ba0d48b, Agent D, "admitted") exists; the Agent D report artifact has since appeared in the working tree (untracked) and was read in full — it is corroborating evidence, not something I authored or fabricated.

---

## 6. Severity summary

| Severity | Count | Findings |
|---|---|---|
| P0 (blocks acceptance) | 4 | F-E-01 fail-closed classifier; F-E-02 18 ELF categories both arches; F-E-03 18 framework fault-injection categories; F-E-04 authoritative inventory |
| P1 (required gap) | 2 | F-E-05 authoritative run_all.sh; F-E-06 documentation reconciliation |
| P2 (informational/condition unsatisfied) | 2 | F-E-07 CI on exact final HEAD; F-E-08 undeclared `cat`/`mkdir` prerequisites |
| Positive verified | 5 | F-E-POS-1…F-E-POS-5 |

Acceptance-relevant mandatory conditions status:
- Baseline audit inspected: YES (re-verified by me)
- 5 subagent reports: 2 of 5 report artifacts present in the working tree (Agent D untracked; Agent E this report, committed 6885613); Agents A–C absent — condition NOT satisfied as committed repo state
- Final independent review: this report
- test_inventory.tsv: NO
- Framework integrity report: NO as committed state (Agent D's report covers framework integrity but is untracked, not part of HEAD b78567a or commit 6885613; Agent D's artifact to commit)
- ELF adversarial report: NO
- Final acceptance report: this report (adverse verdict)
- 18 ELF categories x86-64: NO (8 cases exist, not the 18-category matrix)
- 18 ELF categories AArch64: NO (0)
- Fail-closed classifier: NO (F-E-01)
- 18 framework fault-injection: NO (0 as dedicated suite)
- run_all.sh authoritative: NO (F-E-05)
- run_reloc.sh exact relocation names: YES (for existing relocation suite)
- Documentation reconciliation: NO (F-E-06)
- Two clean runs: executed for existing suites (run_all ×2 identical, negative ×2 both exit 0) — but not for the missing 02.7 suites, which cannot run until implemented
- CI on exact final HEAD: NO (F-E-07; last run 52303508797 is for 3800edf)
- Commit and push: not yet done for Session 02.7 artifacts

---

## 7. Required fixes

1. **Fix `judge()` fail-closed (F-E-01, P0).** PASS must require: an execution record, the invoked command, expected vs actual exit code, expected vs actual output markers, and any required artifact/diagnostic. rc=0 with empty or unrelated output must be FAIL or BLOCKED, never PASS. Re-verify with the same `judge()` demo cases after the fix.
2. **Implement 18 ELF adversarial categories per architecture (F-E-02, P0).** Full category list (per baseline audit §5 D-2): ELF-03 ELF32 class, ELF-04 endianness, ELF-05 machine, ELF-06 type, ELF-07/10 missing/entry issues, ELF-08 entry mismatch, ELF-09 .text, ELF-10 no program headers, ELF-11 no PT_LOAD, ELF-12 no executable PT_LOAD, ELF-13 entry outside LOAD, ELF-14 interpreter, ELF-15 PT_DYNAMIC, ELF-16 truncated header, ELF-17 truncated phdr, ELF-18 symbol table/_start — executed on x86-64 native AND AArch64 cross+QEMU via the argument-driven validation modes already present in `run_x86_64.sh`/`run_aarch64.sh`.
3. **Implement 18 framework fault-injection categories end-to-end (F-E-03, P0).** Inject controlled failures through the REAL runner scripts (truncated/corrupt fixtures, missing tools via PATH, wrong relocation, wrong diagnostic, missing executable, cwd portability, repeat determinism) and assert the real runner classifies FAIL/BLOCKED; do not rely on `judge()` with fabricated values (tests 24–26 pattern is insufficient).
4. **Create `tests/m0/test_inventory.tsv` (F-E-04, P0).** Columns: test ID, architecture, suite, category, expected classification (PASS/FAIL/BLOCKED), mandatory flag, expected exit, execution record (last run, result). This makes the mandatory test count exact and enables declared-vs-actual reconciliation.
5. **Make `run_all.sh` authoritative (F-E-05, P1).** Validate inventory; run x86-64, AArch64, relocation, negative/adversarial, and fault-injection suites; record per-arch results; emit machine-readable + human-readable reports; exit nonzero on any FAIL/BLOCKED/SKIPPED mandatory test; never silently omit a suite.
+6. **Reconcile documentation (F-E-06, P1).** Rewrite `docs/M0_TOOLCHAIN_VALIDATION.md` §1, §11, §13, §14, §H to identify current HEAD `b78567a`, the absence of a CI run for this HEAD, counts by suite/architecture, missing mandatory coverage, and final acceptance status (NOT accepted). Remove "M0 COMPLETE", "28/28 both architectures", and "sub-agent reviews completed" claims that are untrue for this HEAD. Check `docs/ABI.md`, `docs/SPECIFICATION_AUDIT.md`, `docs/DECISION_LOG.md`, `AGENTS.md`, `tests/m0/README.md` for Session 02.7 consistency and update only where contradictions exist (fix spec first, per AGENTS.md working rule). Do not cite `SESSION_02_4_FINAL_REPORT.md` CI runs (52096209047/52117650115, commits `4656e8f`/`4d528ea`) as evidence for b78567a.
+7. **Declare `cat` and `mkdir` as prerequisites (F-E-08, P2).** `cat` (run_x86_64 L300, run_aarch64 L302) and `mkdir` (run_reloc L89) are used but absent from every `check_tool()` and from `make_tooldir()`; PATH restriction can fail mid-suite with cryptic errors. Add `check_tool` calls and include them in `make_tooldir()`, or remove the dependency (`$(< file)` instead of `cat`, portable mkdir equivalent).
 8. **Two clean runs after fixes (P0/P1).** Execute `run_all.sh` and `negative_tests.sh` (plus new adversarial/fault-injection suites) twice each on the fixed tree; both clean, deterministic, exit 0.
 9. **CI on exact final HEAD (F-E-07, P2 but mandatory condition).** Push the Session 02.7 branch/commit and obtain a GitHub Actions run ID for `b78567a` (or the final closure commit). Cannot be done from this environment without credentials; record the run ID in this audit and AGENTS.md when obtained.
 10. **Commit and push.** Commit Session 02.7 artifacts (this report, inventory, fixed scripts/docs, any new suites) — never `*.o`, `*.ali`, `*.elf`, or `build/` artifacts — and push to `origin/main`.

---

## 8. Remaining uncertainty / limitations

- **CI on exact final HEAD:** no run ID exists for `b78567a`; I could not obtain one (no GitHub token, not a GitHub runner, no `gh` approval). Last recorded run `52303508797` is for `3800edf`. This is an unsatisfied condition, not a false claim — I explicitly do not claim it.
- **Subagent reports:** Agent D's framework-integrity report exists as an untracked working-tree file (`docs/m0/session-02.7/agents/agent-D-framework-integrity.md`) and corroborates F-E-01/F-E-02/F-E-04/F-E-05/F-E-06 plus the undeclared `cat`/`mkdir` prerequisite gap; it is not part of HEAD b78567a and not in commit 6885613 (Agent D's artifact to commit). Agents A–C reports absent anywhere in the repo. The Session 02.4 final report's "all five sub-agents completed" refers to an older session (baseline `dfb8504`) and is stale for this HEAD — not used as evidence.
- **Two clean runs:** demonstrated for the existing suites only (run_all ×2 byte-identical exit 0; negative ×2 exit 0). The full Session 02.7 matrix cannot be run twice until the missing suites/inventory exist.
- **Windows 10 host:** no toolchain there (per AGENTS.md Session 01.2 and M0_TOOLCHAIN_VALIDATION.md §2); cloud Linux success does not transfer; readiness NOT claimed.
- **Counts without inventory:** the exact mandatory test count cannot be given until `test_inventory.tsv` exists; current state is 60 executed tests (32 positive + 28 negative) with 54 required-but-missing (36 ELF adversarial + 18 fault-injection).
- **M0_TOOLCHAIN_VALIDATION.md §2 environment values** (Debian 13 trixie, RAM, disk) match this host; the doc's acceptance rows are execution-accurate for the positive suites but overclaim coverage (28/28 both architectures, M0 COMPLETE, sub-agents completed).

---

## 9. Independent conclusion

**M0 is NOT CLOSED and acceptance is NOT granted at HEAD `b78567a2347c6535c45316744af6f619687849f7`.**

The existing M0 positive suites are genuinely green: 32/32 tests PASS across x86-64 native (11), AArch64 cross+QEMU (11), and relocation both arches (10), exit 0, reproducible across two clean runs; `negative_tests.sh` 28/28 PASS, exit 0; `bash -n` clean on all 5 scripts; exact relocation names verified. AArch64 evidence is honestly limited to cross-compilation and QEMU user-mode; native AArch64 and Windows 10 readiness are not claimed.

However, every Session 02.7 condition beyond the existing positive suites is unsatisfied: the classifier is fail-open (demonstrated), ELF adversarial coverage is 8/18 categories on x86-64 only and 0/18 on AArch64, the 18-category framework fault-injection suite does not exist, `test_inventory.tsv` is absent, `run_all.sh` is not authoritative (3 suites only, no reports, no reconciliation), documentation still claims "M0 COMPLETE" and cites CI/sub-agent evidence that belongs to earlier sessions/commits, and no CI run exists for the exact final HEAD. Four P0, two P1, and two P2 findings block acceptance or leave conditions unsatisfied; all required fixes are listed in §7 and are implementable without touching the frozen grammar/types/memory decisions.

Agent D's independent framework-integrity report reaches the same verdict: DO NOT accept M0 closure on framework integrity until the fail-open classifier and the inventory/count gap are remediated and re-verified through the real execution path.

**Verdict:** REJECT / NOT ACCEPTED for M0 closure. Re-audit after §7 fixes are implemented, two clean runs are recorded on the fixed tree, CI run ID for the final HEAD is obtained, and artifacts are committed and pushed.

---
*Agent E — independent acceptance and documentation auditor. Report produced by read-only inspection and actual command execution only; no results fabricated, no synthetic CI run IDs, no claimed subagent reviews that do not exist in the repository.*
