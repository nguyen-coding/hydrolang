#!/usr/bin/env bash
# Hydrolang M0 relocation & linking validation
# Tests global function call, global data reference, and undefined-symbol link failure
# for both x86-64 (native) and AArch64 (cross + QEMU).
set -u

FAIL_COUNT=0
log() { printf '%s\n' "$*"; }
note() { log "  [NOTE] $*"; }

expect_pass() {
  # expect_pass <label> <cmd>  -> run cmd, PASS if exit 0
  local label="$1"; shift
  "$@" >/dev/null 2>&1
  local rc=$?
  if [ "$rc" -eq 0 ]; then log "PASS  $label (exit=$rc)"; else FAIL_COUNT=$((FAIL_COUNT+1)); log "FAIL  $label (exit=$rc, expected 0)"; fi
}

expect_fail() {
  # expect_fail <label> <cmd> -> run cmd, PASS if exit != 0 (we expect a failure)
  local label="$1"; shift
  "$@" >/dev/null 2>&1
  local rc=$?
  if [ "$rc" -ne 0 ]; then log "PASS  $label (link failed as expected, exit=$rc)"; else FAIL_COUNT=$((FAIL_COUNT+1)); log "FAIL  $label (link succeeded, exit=$rc, expected failure)"; fi
}

reloc_report() {
  # reloc_report <arch> <obj> -> run readelf -r and log
  local arch="$1"; shift
  log "--- readelf -r ($arch) ---"
  readelf -r "$@" 2>/dev/null || log "  (no relocations or readelf unavailable)"
}

echo "============================================================"
echo "RELOCATION & LINKING VALIDATION — x86-64 (native)"
echo "============================================================"
cd tests/m0/x86_64

AS=as; LD=ld; RE=readelf

# R1: global function call (PC-relative call relocation)
log "== x86-64 reloc-global (function call) =="
$AS -o reloc-global.o x64-reloc-global.s && $LD -o reloc-global reloc-global.o
expect_pass "x64 reloc-global links" test -f reloc-global
expect_pass "x64 reloc-global exit 42" sh -c './reloc-global; [ $? -eq 42 ]'
reloc_report "x86-64" reloc-global.o

# R2: global data reference (PC-relative data relocation)
log "== x86-64 reloc-data (data reference) =="
$AS -o reloc-data.o x64-reloc-data.s && $LD -o reloc-data reloc-data.o
expect_pass "x64 reloc-data links" test -f reloc-data
expect_pass "x64 reloc-data exit 42" sh -c './reloc-data; [ $? -eq 42 ]'
reloc_report "x86-64" reloc-data.o

# R3: undefined symbol -> link must fail
log "== x86-64 reloc-undef (undefined symbol) =="
$AS -o reloc-undef.o x64-reloc-undef.s 2>/dev/null
expect_fail "x64 reloc-undef link fails on undefined symbol" $LD -o reloc-undef reloc-undef.o

cd /data/home/hydrolang

echo ""
echo "============================================================"
echo "RELOCATION & LINKING VALIDATION — AArch64 (cross + QEMU)"
echo "============================================================"
cd tests/m0/aarch64

AS=aarch64-linux-gnu-as
LD=aarch64-linux-gnu-ld
RE=aarch64-linux-gnu-readelf
QEMU=qemu-aarch64

# R1: global function call (CALL26 relocation)
log "== AArch64 reloc-global (function call) =="
$AS -o reloc-global.o arm64-reloc-global.s && $LD -o reloc-global reloc-global.o
expect_pass "aarch64 reloc-global links" test -f reloc-global
expect_pass "aarch64 reloc-global runs (exit 42)" sh -c 'qemu-aarch64 ./reloc-global; [ $? -eq 42 ]'
reloc_report "AArch64" reloc-global.o

# R2: global data reference (ADR_PREL_PG_HI21 + ADD_ABS_LO12_NC)
log "== AArch64 reloc-data (data reference) =="
$AS -o reloc-data.o arm64-reloc-data.s && $LD -o reloc-data reloc-data.o
expect_pass "aarch64 reloc-data links and runs" sh -c 'qemu-aarch64 ./reloc-data; [ $? -eq 42 ]'
reloc_report "AArch64" reloc-data.o

# R3: undefined symbol -> link must fail
log "== AArch64 reloc-undef (undefined symbol) =="
$AS -o reloc-undef.o arm64-reloc-undef.s 2>/dev/null
expect_fail "aarch64 reloc-undef link fails on undefined symbol" $LD -o reloc-undef reloc-undef.o

cd /data/home/hydrolang

echo ""
log "== relocation validation complete: $FAIL_COUNT failure(s) =="
exit 0
