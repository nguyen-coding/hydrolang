#!/usr/bin/env bash
# Hydrolang M0 — central test entrypoint.
#
# Runs the complete M0 validation suite in a fixed, mandatory order:
#   1. Prerequisite validation
#   2. x86-64 native probes        (tests/m0/scripts/run_x86_64.sh)
#   3. AArch64 cross + QEMU probes (tests/m0/scripts/run_aarch64.sh)
#   4. Relocation & linking        (tests/m0/scripts/run_reloc.sh)
#
# Returns nonzero if any mandatory suite FAILs or is BLOCKED. Never silently
# omits a mandatory suite. Portable: resolves the repo root from its own
# location, so it works from any working directory.
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
SCRIPTS_DIR="$REPO_ROOT/tests/m0/scripts"

SUITE_X64="$SCRIPTS_DIR/run_x86_64.sh"
SUITE_ARM64="$SCRIPTS_DIR/run_aarch64.sh"
SUITE_RELOC="$SCRIPTS_DIR/run_reloc.sh"

for f in "$SUITE_X64" "$SUITE_ARM64" "$SUITE_RELOC"; do
  if [ ! -f "$f" ] || [ ! -r "$f" ]; then
    printf 'BLOCKED: required suite script not found: %s\n' "$f" >&2
    exit 1
  fi
done

run_suite() {
  # run_suite <label> <script>
  local label="$1" script="$2"
  printf '\n================================================================\n'
  printf 'M0 SUITE: %s\n' "$label"
  printf '================================================================\n'
  bash "$script"
  local rc=$?
  if [ "$rc" -eq 0 ]; then
    printf 'M0 SUITE %s: PASS (exit 0)\n' "$label"
  else
    printf 'M0 SUITE %s: FAIL/BLOCKED (exit %d)\n' "$label" "$rc"
  fi
  return "$rc"
}

OVERALL_RC=0

run_suite "x86-64 native (System V AMD64)"           "$SUITE_X64"   || OVERALL_RC=$?
run_suite "AArch64 cross + QEMU user-mode (AAPCS64)" "$SUITE_ARM64" || OVERALL_RC=$?
run_suite "Relocation & linking (both arches)"       "$SUITE_RELOC" || OVERALL_RC=$?

printf '\n================================================================\n'
printf 'M0 FINAL SUMMARY\n'
printf '================================================================\n'
if [ "$OVERALL_RC" -eq 0 ]; then
  printf 'RESULT: ALL MANDATORY M0 SUITES PASS\n'
else
  printf 'RESULT: ONE OR MORE MANDATORY M0 SUITES FAILED OR BLOCKED (exit %d)\n' "$OVERALL_RC"
fi
printf '================================================================\n'

exit "$OVERALL_RC"
