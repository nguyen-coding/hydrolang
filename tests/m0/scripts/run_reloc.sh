#!/usr/bin/env bash
# Hydrolang M0 relocation & linking validation
# Tests global function call, global data reference, and undefined-symbol link failure
# for both x86-64 (native) and AArch64 (cross + QEMU).
set -u

FAIL_COUNT=0
BLOCKED_COUNT=0
log() { printf '%s\n' "$*"; }

report() {
  local test_id="$1" arch="$2" desc="$3" input="$4" cmd="$5" exit_status="$6" expected="$7" actual="$8" result="$9"
  log "------------------------------------------------------------"
  log "Test ID      : $test_id"
  log "Architecture : $arch"
  log "Description  : $desc"
  log "Input file   : $input"
  log "Command      : $cmd"
  log "Exit status  : $exit_status"
  log "Expected     : $expected"
  log "Actual       : $actual"
  log "Result       : $result"
  log "------------------------------------------------------------"
}

pass_if() {
  local test_id="$1" arch="$2" desc="$3" input="$4" cmd="$5" actual_exit="$6" expected_exit="$7" actual_detail="$8"
  local result
  if [ "$actual_exit" -eq "$expected_exit" ]; then
    result="PASS"
  else
    result="FAIL"
    FAIL_COUNT=$((FAIL_COUNT + 1))
  fi
  report "$test_id" "$arch" "$desc" "$input" "$cmd" "$actual_exit" "$expected_exit" "$actual_detail" "$result"
}

fail_if() {
  local test_id="$1" arch="$2" desc="$3" input="$4" cmd="$5" actual_exit="$6" actual_detail="$7"
  FAIL_COUNT=$((FAIL_COUNT + 1))
  report "$test_id" "$arch" "$desc" "$input" "$cmd" "$actual_exit" "nonzero (expected failure)" "$actual_detail" "FAIL"
}

blocked_if() {
  local test_id="$1" arch="$2" desc="$3" input="$4" cmd="$5" reason="$6"
  BLOCKED_COUNT=$((BLOCKED_COUNT + 1))
  report "$test_id" "$arch" "$desc" "$input" "$cmd" "n/a" "n/a" "BLOCKED: $reason" "BLOCKED"
}

check_tool() {
  local tool="$1"
  if ! command -v "$tool" >/dev/null 2>&1; then
    log "BLOCKED: required tool '$tool' not found on PATH"
    return 1
  fi
  return 0
}

echo "============================================================"
echo "RELOCATION & LINKING VALIDATION — x86-64 (native)"
echo "============================================================"
cd tests/m0/x86_64 || { log "BLOCKED: cannot cd to tests/m0/x86_64"; exit 1; }

AS=as; LD=ld; RE=readelf

check_tool "$AS" || blocked_if "RELOC-X64-TOOL" "x86-64" "tool check" "n/a" "$AS" "missing"
check_tool "$LD" || blocked_if "RELOC-X64-TOOL" "x86-64" "tool check" "n/a" "$LD" "missing"
check_tool "$RE" || blocked_if "RELOC-X64-TOOL" "x86-64" "tool check" "n/a" "$RE" "missing"

if [ "$BLOCKED_COUNT" -gt 0 ]; then
  cd /data/home/hydrolang || exit 1
  exit 1
fi

# R1: global function call (PC-relative call relocation)
log "== x86-64 reloc-global (function call) =="
$AS -o reloc-global.o x64-reloc-global.s && $LD -o reloc-global reloc-global.o
pass_if "RELOC-X64-01" "x86-64" "global function call relocation (R_X86_64_PLT32)" "x64-reloc-global.s" "$AS -o reloc-global.o x64-reloc-global.s && $LD -o reloc-global reloc-global.o" 0 "0" "exit=0 executable=yes"
./reloc-global; rc=$?
pass_if "RELOC-X64-02" "x86-64" "global function call executes (exit 42)" "x64-reloc-global.s" "./reloc-global" "$rc" "42" "exit=$rc"
log "--- readelf -r (x86-64) ---"
$RE -r reloc-global.o 2>/dev/null || log "  (no relocations or readelf unavailable)"

# R2: global data reference (PC-relative data relocation)
log "== x86-64 reloc-data (data reference) =="
$AS -o reloc-data.o x64-reloc-data.s && $LD -o reloc-data reloc-data.o
pass_if "RELOC-X64-03" "x86-64" "global data reference relocation (R_X86_64_32S)" "x64-reloc-data.s" "$AS -o reloc-data.o x64-reloc-data.s && $LD -o reloc-data reloc-data.o" 0 "0" "exit=0 executable=yes"
./reloc-data; rc=$?
pass_if "RELOC-X64-04" "x86-64" "global data reference loads value (exit 42)" "x64-reloc-data.s" "./reloc-data" "$rc" "42" "exit=$rc"
log "--- readelf -r (x86-64) ---"
$RE -r reloc-data.o 2>/dev/null || log "  (no relocations or readelf unavailable)"

# R3: undefined symbol -> link must fail
log "== x86-64 reloc-undef (undefined symbol) =="
$AS -o reloc-undef.o x64-reloc-undef.s 2>/dev/null
$LD -o reloc-undef reloc-undef.o 2>/dev/null
ld_rc=$?
if [ "$ld_rc" -ne 0 ]; then
  log "PASS  RELOC-X64-05 (x86-64) undefined symbol link fails as expected (exit=$ld_rc)"
else
  FAIL_COUNT=$((FAIL_COUNT + 1))
  log "FAIL  RELOC-X64-05 (x86-64) undefined symbol link succeeded (expected failure)"
fi

cd /data/home/hydrolang || exit 1

echo ""
echo "============================================================"
echo "RELOCATION & LINKING VALIDATION — AArch64 (cross + QEMU)"
echo "============================================================"
cd tests/m0/aarch64 || { log "BLOCKED: cannot cd to tests/m0/aarch64"; exit 1; }

AS=aarch64-linux-gnu-as
LD=aarch64-linux-gnu-ld
RE=aarch64-linux-gnu-readelf
QEMU=qemu-aarch64

check_tool "$AS"   || blocked_if "RELOC-ARM64-TOOL" "aarch64" "tool check" "n/a" "$AS" "missing"
check_tool "$LD"   || blocked_if "RELOC-ARM64-TOOL" "aarch64" "tool check" "n/a" "$LD" "missing"
check_tool "$RE"   || blocked_if "RELOC-ARM64-TOOL" "aarch64" "tool check" "n/a" "$RE" "missing"
check_tool "$QEMU" || blocked_if "RELOC-ARM64-TOOL" "aarch64" "tool check" "n/a" "$QEMU" "missing"

if [ "$BLOCKED_COUNT" -gt 0 ]; then
  cd /data/home/hydrolang || exit 1
  exit 1
fi

# R1: global function call (CALL26 relocation)
log "== AArch64 reloc-global (function call) =="
$AS -o reloc-global.o arm64-reloc-global.s && $LD -o reloc-global reloc-global.o
pass_if "RELOC-ARM64-01" "aarch64" "global function call relocation (R_AARCH64_CALL26)" "arm64-reloc-global.s" "$AS -o reloc-global.o arm64-reloc-global.s && $LD -o reloc-global reloc-global.o" 0 "0" "exit=0 executable=yes"
$QEMU ./reloc-global; rc=$?
pass_if "RELOC-ARM64-02" "aarch64" "global function call executes (exit 42)" "arm64-reloc-global.s" "qemu-aarch64 ./reloc-global" "$rc" "42" "exit=$rc"
log "--- readelf -r (AArch64) ---"
$RE -r reloc-global.o 2>/dev/null || log "  (no relocations or readelf unavailable)"

# R2: global data reference (ADR_PREL_PG_HI21 + ADD_ABS_LO12_NC)
log "== AArch64 reloc-data (data reference) =="
$AS -o reloc-data.o arm64-reloc-data.s && $LD -o reloc-data reloc-data.o
pass_if "RELOC-ARM64-03" "aarch64" "global data reference relocation (ADR_PREL+ADD_ABS)" "arm64-reloc-data.s" "$AS -o reloc-data.o arm64-reloc-data.s && $LD -o reloc-data reloc-data.o" 0 "0" "exit=0 executable=yes"
$QEMU ./reloc-data; rc=$?
pass_if "RELOC-ARM64-04" "aarch64" "global data reference loads value (exit 42)" "arm64-reloc-data.s" "qemu-aarch64 ./reloc-data" "$rc" "42" "exit=$rc"
log "--- readelf -r (AArch64) ---"
$RE -r reloc-data.o 2>/dev/null || log "  (no relocations or readelf unavailable)"

# R3: undefined symbol -> link must fail
log "== AArch64 reloc-undef (undefined symbol) =="
$AS -o reloc-undef.o arm64-reloc-undef.s 2>/dev/null
$LD -o reloc-undef reloc-undef.o 2>/dev/null
ld_rc=$?
if [ "$ld_rc" -ne 0 ]; then
  log "PASS  RELOC-ARM64-05 (aarch64) undefined symbol link fails as expected (exit=$ld_rc)"
else
  FAIL_COUNT=$((FAIL_COUNT + 1))
  log "FAIL  RELOC-ARM64-05 (aarch64) undefined symbol link succeeded (expected failure)"
fi

cd /data/home/hydrolang || exit 1

TOTAL=$((FAIL_COUNT + BLOCKED_COUNT))
echo ""
log "== relocation validation complete: $FAIL_COUNT failure(s), $BLOCKED_COUNT blocked =="
if [ "$TOTAL" -gt 0 ]; then
  exit 1
else
  exit 0
fi
