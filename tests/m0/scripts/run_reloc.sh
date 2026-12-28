#!/usr/bin/env bash
# Hydrolang M0 relocation & linking validation.
#
# Tests global function call, global data reference, and undefined-symbol link
# failure for both x86-64 (native) and AArch64 (cross + QEMU).
#
# Design goals (M0 closure requirements, F-02-03):
#   * PASS only when every step (assemble -> inspect reloc -> link -> execute)
#     succeeds AND the observed relocation type matches the expected type AND
#     the observed exit code matches the expected exit code.
#   * Undefined-symbol: assembler MUST succeed, object MUST exist and contain
#     the undefined symbol, linker MUST fail, diagnostic MUST name the symbol.
#     A failed assembler never counts as a successful undefined-symbol test.
#   * No `&&`-chained PASS that masks which step failed; every step's exit
#     code captured independently.
#   * Portable: repo root resolved from this script's own location; isolated
#     temp dir per arch under one parent temp dir; source fixtures never modified.
#   * Single cleanup trap removes the entire parent temp dir on EXIT, INT, TERM.
set -u

FAIL_COUNT=0
BLOCKED_COUNT=0
PASS_COUNT=0

log() { printf '%s\n' "$*"; }

# report <test_id> <arch> <desc> <input> <cmd> <exit_status> <expected> <actual> <result>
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
  case "$result" in
    PASS)   PASS_COUNT=$((PASS_COUNT + 1));;
    FAIL)   FAIL_COUNT=$((FAIL_COUNT + 1));;
    BLOCKED) BLOCKED_COUNT=$((BLOCKED_COUNT + 1));;
  esac
}

# pass_if <test_id> <arch> <desc> <input> <cmd> <actual_exit> <expected_exit> <actual_detail>
pass_if() {
  local test_id="$1" arch="$2" desc="$3" input="$4" cmd="$5" actual_exit="$6" expected_exit="$7" actual_detail="$8"
  local result
  if [ "$actual_exit" -eq "$expected_exit" ]; then
    result="PASS"
  else
    result="FAIL"
  fi
  report "$test_id" "$arch" "$desc" "$input" "$cmd" "$actual_exit" "$expected_exit" "$actual_detail" "$result"
}

# blocked_if <test_id> <arch> <desc> <input> <cmd> <reason>
blocked_if() {
  local test_id="$1" arch="$2" desc="$3" input="$4" cmd="$5" reason="$6"
  BLOCKED_COUNT=$((BLOCKED_COUNT + 1))
  report "$test_id" "$arch" "$desc" "$input" "$cmd" "n/a" "n/a" "BLOCKED: $reason" "BLOCKED"
}

# check_tool <tool> -> 0 if available, reports BLOCKED and returns 1 if missing
check_tool() {
  local tool="$1"
  if ! command -v "$tool" >/dev/null 2>&1; then
    log "BLOCKED: required tool '$tool' not found on PATH"
    return 1
  fi
  return 0
}

# Path resolution (portable; no hardcoded workspace paths)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"

# --- Single parent temp dir + per-arch subdirs, one cleanup trap -------------
PARENT_WORK="$(mktemp -d "${TMPDIR:-/tmp}/hydrolang-m0-reloc.XXXXXXXX" 2>/dev/null)"
if [ -z "$PARENT_WORK" ] || [ ! -d "$PARENT_WORK" ]; then
  printf 'BLOCKED: cannot create temporary output directory\n' >&2
  exit 1
fi
WORK_X64="$PARENT_WORK/x86-64"
WORK_ARM64="$PARENT_WORK/aarch64"
mkdir -p "$WORK_X64" "$WORK_ARM64"

cleanup() {
  rm -rf "$PARENT_WORK" 2>/dev/null
}
trap 'cleanup' EXIT
trap 'cleanup; exit 130' INT
trap 'cleanup; exit 143' TERM

# --- x86-64 (native) ---------------------------------------------------------
echo "============================================================"
echo "RELOCATION & LINKING VALIDATION — x86-64 (native)"
echo "============================================================"

X64_FIXTURE_DIR="${M0_X64_FIXTURE_DIR:-$REPO_ROOT/tests/m0/x86_64}"
AS=as; LD=ld; RE=readelf; NM=nm

check_tool "$AS" || blocked_if "RELOC-X64-TOOL" "x86-64" "tool check" "n/a" "$AS" "missing"
check_tool "$LD" || blocked_if "RELOC-X64-TOOL" "x86-64" "tool check" "n/a" "$LD" "missing"
check_tool "$RE" || blocked_if "RELOC-X64-TOOL" "x86-64" "tool check" "n/a" "$RE" "missing"
check_tool "$NM" || blocked_if "RELOC-X64-TOOL" "x86-64" "tool check" "n/a" "$NM" "missing"

if [ "$BLOCKED_COUNT" -gt 0 ]; then
  log "== x86-64 relocation BLOCKED: $BLOCKED_COUNT required tool(s) =="
  exit 1
fi

cp "$X64_FIXTURE_DIR"/*.s "$WORK_X64/" || { log "BLOCKED: cannot copy x86-64 fixtures"; exit 1; }
cd "$WORK_X64" || exit 1

# R1: global function call (R_X86_64_PLT32)
log "== x86-64 reloc-global (function call) =="
$AS -o reloc-global.o x64-reloc-global.s
as_rc=$?
if [ "$as_rc" -ne 0 ] || [ ! -f reloc-global.o ]; then
  report "RELOC-X64-01" "x86-64" "global function call: assemble+object" "x64-reloc-global.s" \
    "$AS -o reloc-global.o x64-reloc-global.s" "$as_rc" "0" "assembler failed (rc=$as_rc) object=$([ -f reloc-global.o ] && echo yes || echo no)" "FAIL"
else
  reloc_out=$($RE -r -W reloc-global.o 2>/dev/null) || reloc_out=""
  if printf '%s\n' "$reloc_out" | grep -Eq 'R_X86_64_PLT32[[:space:]]+[0-9a-fx]+[[:space:]]+get_value[[:space:]]'; then
    $LD -o reloc-global reloc-global.o
    ld_rc=$?
    if [ "$ld_rc" -ne 0 ] || [ ! -f reloc-global ]; then
      report "RELOC-X64-01" "x86-64" "global function call: link" "x64-reloc-global.s" \
        "$LD -o reloc-global reloc-global.o" "$ld_rc" "0" "linker failed (rc=$ld_rc)" "FAIL"
    else
      report "RELOC-X64-01" "x86-64" "global function call relocation (R_X86_64_PLT32)" "x64-reloc-global.s" \
        "$AS -o reloc-global.o x64-reloc-global.s; $LD -o reloc-global reloc-global.o" "0" "0" "exit=0 executable=yes reloc=R_X86_64_PLT32" "PASS"
      ./reloc-global; exec_rc=$?
      exec_ok="no"; [ "$exec_rc" -eq 42 ] && exec_ok="yes"
      exec_rc_final=0; [ "$exec_ok" = "yes" ] || exec_rc_final=1
      report "RELOC-X64-02" "x86-64" "global function call executes (exit derived from called function)" "x64-reloc-global.s" \
        "./reloc-global" "$exec_rc_final" "0" "exit=$exec_rc (expected 42) exec_ok=$exec_ok" "$([ "$exec_ok" = "yes" ] && echo PASS || echo FAIL)"
    fi
  else
    report "RELOC-X64-01" "x86-64" "global function call: relocation type R_X86_64_PLT32" "x64-reloc-global.s" \
      "$RE -r reloc-global.o" "1" "0" "expected R_X86_64_PLT32 not found" "FAIL"
    log "--- readelf -r output ---"; printf '%s\n' "$reloc_out"
  fi
fi

# R2: global data reference (R_X86_64_32S)
log "== x86-64 reloc-data (data reference) =="
$AS -o reloc-data.o x64-reloc-data.s
as_rc=$?
if [ "$as_rc" -ne 0 ] || [ ! -f reloc-data.o ]; then
  report "RELOC-X64-03" "x86-64" "global data reference: assemble+object" "x64-reloc-data.s" \
    "$AS -o reloc-data.o x64-reloc-data.s" "$as_rc" "0" "assembler failed (rc=$as_rc) object=$([ -f reloc-data.o ] && echo yes || echo no)" "FAIL"
else
  reloc_out=$($RE -r -W reloc-data.o 2>/dev/null) || reloc_out=""
  if printf '%s\n' "$reloc_out" | grep -Eq 'R_X86_64_32S[[:space:]]+[0-9a-fx]+[[:space:]]+\.rodata[[:space:]]'; then
    $LD -o reloc-data reloc-data.o
    ld_rc=$?
    if [ "$ld_rc" -ne 0 ] || [ ! -f reloc-data ]; then
      report "RELOC-X64-03" "x86-64" "global data reference: link" "x64-reloc-data.s" \
        "$LD -o reloc-data reloc-data.o" "$ld_rc" "0" "linker failed (rc=$ld_rc)" "FAIL"
    else
      report "RELOC-X64-03" "x86-64" "global data reference relocation (R_X86_64_32S)" "x64-reloc-data.s" \
        "$AS -o reloc-data.o x64-reloc-data.s; $LD -o reloc-data reloc-data.o" "0" "0" "exit=0 executable=yes reloc=R_X86_64_32S" "PASS"
      ./reloc-data; exec_rc=$?
      exec_ok="no"; [ "$exec_rc" -eq 42 ] && exec_ok="yes"
      exec_rc_final=0; [ "$exec_ok" = "yes" ] || exec_rc_final=1
      report "RELOC-X64-04" "x86-64" "global data reference loads value from symbol (exit=$exec_rc)" "x64-reloc-data.s" \
        "./reloc-data" "$exec_rc_final" "0" "exit=$exec_rc (expected 42) exec_ok=$exec_ok" "$([ "$exec_ok" = "yes" ] && echo PASS || echo FAIL)"
    fi
  else
    report "RELOC-X64-03" "x86-64" "global data reference: relocation type R_X86_64_32S" "x64-reloc-data.s" \
      "$RE -r reloc-data.o" "1" "0" "expected R_X86_64_32S not found" "FAIL"
    log "--- readelf -r output ---"; printf '%s\n' "$reloc_out"
  fi
fi

# R3: undefined symbol -> linker must fail (x86-64)
log "== x86-64 reloc-undef (undefined symbol) =="
$AS -o reloc-undef.o x64-reloc-undef.s 2>/dev/null
as_rc=$?
obj_valid="no"
if [ "$as_rc" -eq 0 ] && [ -f reloc-undef.o ]; then obj_valid="yes"; fi
if [ "$obj_valid" = "no" ]; then
  report "RELOC-X64-05" "x86-64" "undefined symbol: assembler must succeed + object valid" "x64-reloc-undef.s" \
    "$AS -o reloc-undef.o x64-reloc-undef.s" "$as_rc" "0" "assembler failed (rc=$as_rc) — not a valid undefined-symbol test" "FAIL"
else
  # Require exactly the undefined U symbol type (not D), with anchored symbol name.
  has_undef="no"
  if $NM reloc-undef.o 2>/dev/null | grep -Eq '(^|[[:space:]])U missing_sym$'; then has_undef="yes"; fi
  if [ "$has_undef" = "no" ]; then
    report "RELOC-X64-05" "x86-64" "undefined symbol: object contains undefined 'missing_sym' (U type)" "x64-reloc-undef.s" \
      "$NM reloc-undef.o" "1" "0" "undefined symbol 'missing_sym' not found in object" "FAIL"
  else
    ld_err=$($LD -o reloc-undef reloc-undef.o 2>&1); ld_rc=$?
    if [ "$ld_rc" -eq 0 ]; then
      report "RELOC-X64-05" "x86-64" "undefined symbol: linker must fail" "x64-reloc-undef.s" \
        "$LD -o reloc-undef reloc-undef.o" "$ld_rc" "nonzero" "linker unexpectedly succeeded" "FAIL"
    else
      diag_ok="no"
      # Diagnostic must name the exact undefined symbol, not just contain it as a substring.
      # GNU ld emits `undefined reference to 'missing_sym'`; check for the symbol
      # followed by a closing quote or end of line.
      if printf '%s\n' "$ld_err" | grep -q "missing_sym'" || printf '%s\n' "$ld_err" | grep -q 'missing_sym$'; then diag_ok="yes"; fi
      report "RELOC-X64-05" "x86-64" "undefined symbol: assembler OK + object has U missing_sym + linker fails + diagnostic names symbol" "x64-reloc-undef.s" \
        "$AS -o reloc-undef.o x64-reloc-undef.s; $LD -o reloc-undef reloc-undef.o" "$ld_rc" "nonzero" "assembler rc=$as_rc object=yes undefined=missing_sym link_rc=$ld_rc diag_names_symbol=$diag_ok" "$([ "$diag_ok" = "yes" ] && echo PASS || echo FAIL)"
    fi
  fi
fi

############################################################################
# AArch64 (cross + QEMU)
############################################################################
echo ""
echo "============================================================"
echo "RELOCATION & LINKING VALIDATION — AArch64 (cross + QEMU)"
echo "============================================================"

ARM64_FIXTURE_DIR="${M0_ARM64_FIXTURE_DIR:-$REPO_ROOT/tests/m0/aarch64}"
AS=aarch64-linux-gnu-as
LD=aarch64-linux-gnu-ld
RE=aarch64-linux-gnu-readelf
NM=aarch64-linux-gnu-nm
QEMU=qemu-aarch64

check_tool "$AS"   || blocked_if "RELOC-ARM64-TOOL" "aarch64" "tool check" "n/a" "$AS" "missing"
check_tool "$LD"   || blocked_if "RELOC-ARM64-TOOL" "aarch64" "tool check" "n/a" "$LD" "missing"
check_tool "$RE"   || blocked_if "RELOC-ARM64-TOOL" "aarch64" "tool check" "n/a" "$RE" "missing"
check_tool "$NM"   || blocked_if "RELOC-ARM64-TOOL" "aarch64" "tool check" "n/a" "$NM" "missing"
check_tool "$QEMU" || blocked_if "RELOC-ARM64-TOOL" "aarch64" "tool check" "n/a" "$QEMU" "missing"

if [ "$BLOCKED_COUNT" -gt 0 ]; then
  log "== AArch64 relocation BLOCKED: $BLOCKED_COUNT required tool(s) =="
  exit 1
fi

cp "$ARM64_FIXTURE_DIR"/*.s "$WORK_ARM64/" || { log "BLOCKED: cannot copy AArch64 fixtures"; exit 1; }
cd "$WORK_ARM64" || exit 1

# R1: global function call (R_AARCH64_CALL26)
log "== AArch64 reloc-global (function call) =="
$AS -o reloc-global.o arm64-reloc-global.s
as_rc=$?
if [ "$as_rc" -ne 0 ] || [ ! -f reloc-global.o ]; then
  report "RELOC-ARM64-01" "aarch64" "global function call: assemble+object" "arm64-reloc-global.s" \
    "$AS -o reloc-global.o arm64-reloc-global.s" "$as_rc" "0" "assembler failed (rc=$as_rc) object=$([ -f reloc-global.o ] && echo yes || echo no)" "FAIL"
else
  reloc_out=$($RE -r -W reloc-global.o 2>/dev/null) || reloc_out=""
  if printf '%s\n' "$reloc_out" | grep -Eq 'R_AARCH64_CALL26[[:space:]]+[0-9a-fx]+[[:space:]]+get_value[[:space:]]'; then
    $LD -o reloc-global reloc-global.o
    ld_rc=$?
    if [ "$ld_rc" -ne 0 ] || [ ! -f reloc-global ]; then
      report "RELOC-ARM64-01" "aarch64" "global function call: link" "arm64-reloc-global.s" \
        "$LD -o reloc-global reloc-global.o" "$ld_rc" "0" "linker failed (rc=$ld_rc)" "FAIL"
    else
      report "RELOC-ARM64-01" "aarch64" "global function call relocation (R_AARCH64_CALL26)" "arm64-reloc-global.s" \
        "$AS -o reloc-global.o arm64-reloc-global.s; $LD -o reloc-global reloc-global.o" "0" "0" "exit=0 executable=yes reloc=R_AARCH64_CALL26" "PASS"
      $QEMU ./reloc-global; exec_rc=$?
      exec_ok="no"; [ "$exec_rc" -eq 42 ] && exec_ok="yes"
      exec_rc_final=0; [ "$exec_ok" = "yes" ] || exec_rc_final=1
      report "RELOC-ARM64-02" "aarch64" "global function call executes (exit derived from called function)" "arm64-reloc-global.s" \
        "qemu-aarch64 ./reloc-global" "$exec_rc_final" "0" "exit=$exec_rc (expected 42) exec_ok=$exec_ok" "$([ "$exec_ok" = "yes" ] && echo PASS || echo FAIL)"
    fi
  else
    report "RELOC-ARM64-01" "aarch64" "global function call: relocation type R_AARCH64_CALL26" "arm64-reloc-global.s" \
      "$RE -r reloc-global.o" "1" "0" "expected R_AARCH64_CALL26 not found" "FAIL"
    log "--- readelf -r output ---"; printf '%s\n' "$reloc_out"
  fi
fi

# R2: global data reference (R_AARCH64_ADR_PREL_PG_HI21 + R_AARCH64_ADD_ABS_LO12_NC)
log "== AArch64 reloc-data (data reference) =="
$AS -o reloc-data.o arm64-reloc-data.s
as_rc=$?
if [ "$as_rc" -ne 0 ] || [ ! -f reloc-data.o ]; then
  report "RELOC-ARM64-03" "aarch64" "global data reference: assemble+object" "arm64-reloc-data.s" \
    "$AS -o reloc-data.o arm64-reloc-data.s" "$as_rc" "0" "assembler failed (rc=$as_rc) object=$([ -f reloc-data.o ] && echo yes || echo no)" "FAIL"
else
  reloc_out=$($RE -r -W reloc-data.o 2>/dev/null) || reloc_out=""
  has_adr="no"; has_add="no"
  has_adr_sym="no"; has_add_sym="no"
  # Exact relocation names only (readelf -r -W emits full names; default
  # readelf -r truncates long names such as R_AARCH64_ADR_PRE / R_AARCH64_ADD_ABS).
  # Truncated or unrelated relocation names must be rejected.
  # Anchored to relocation entry lines: type name followed by info value and symbol name.
  printf '%s\n' "$reloc_out" | grep -Eq 'R_AARCH64_ADR_PREL_PG_HI21[[:space:]]+[0-9a-fx]+[[:space:]]+\.rodata[[:space:]]' && has_adr="yes"
  printf '%s\n' "$reloc_out" | grep -Eq 'R_AARCH64_ADD_ABS_LO12_NC[[:space:]]+[0-9a-fx]+[[:space:]]+\.rodata[[:space:]]' && has_add="yes"
  # Confirm relocation symbol names are exact.
  printf '%s\n' "$reloc_out" | grep -Eq 'R_AARCH64_ADR_PREL_PG_HI21[[:space:]].*[[:space:]]\.rodata[[:space:]]' && has_adr_sym="yes"
  printf '%s\n' "$reloc_out" | grep -Eq 'R_AARCH64_ADD_ABS_LO12_NC[[:space:]].*[[:space:]]\.rodata[[:space:]]' && has_add_sym="yes"
  if [ "$has_adr" = "yes" ] && [ "$has_add" = "yes" ] && [ "$has_adr_sym" = "yes" ] && [ "$has_add_sym" = "yes" ]; then
    $LD -o reloc-data reloc-data.o
    ld_rc=$?
    if [ "$ld_rc" -ne 0 ] || [ ! -f reloc-data ]; then
      report "RELOC-ARM64-03" "aarch64" "global data reference: link" "arm64-reloc-data.s" \
        "$LD -o reloc-data reloc-data.o" "$ld_rc" "0" "linker failed (rc=$ld_rc)" "FAIL"
    else
      report "RELOC-ARM64-03" "aarch64" "global data reference relocation (R_AARCH64_ADR_PREL_PG_HI21+R_AARCH64_ADD_ABS_LO12_NC)" "arm64-reloc-data.s" \
        "$AS -o reloc-data.o arm64-reloc-data.s; $LD -o reloc-data reloc-data.o" "0" "0" "exit=0 executable=yes reloc=ADR_PREL+ADD_ABS" "PASS"
      $QEMU ./reloc-data; exec_rc=$?
      exec_ok="no"; [ "$exec_rc" -eq 42 ] && exec_ok="yes"
      exec_rc_final=0; [ "$exec_ok" = "yes" ] || exec_rc_final=1
      report "RELOC-ARM64-04" "aarch64" "global data reference loads value from symbol (exit=$exec_rc)" "arm64-reloc-data.s" \
        "qemu-aarch64 ./reloc-data" "$exec_rc_final" "0" "exit=$exec_rc (expected 42) exec_ok=$exec_ok" "$([ "$exec_ok" = "yes" ] && echo PASS || echo FAIL)"
    fi
  else
    report "RELOC-ARM64-03" "aarch64" "global data reference: relocation type(s) R_AARCH64_ADR_PREL_PG_HI21+R_AARCH64_ADD_ABS_LO12_NC" "arm64-reloc-data.s" \
      "$RE -r reloc-data.o" "1" "0" "expected relocations not found (ADR_PREL=$has_adr ADD_ABS=$has_add)" "FAIL"
    log "--- readelf -r output ---"; printf '%s\n' "$reloc_out"
  fi
fi

# R3: undefined symbol -> linker must fail (AArch64)
log "== AArch64 reloc-undef (undefined symbol) =="
$AS -o reloc-undef.o arm64-reloc-undef.s 2>/dev/null
as_rc=$?
obj_valid="no"
if [ "$as_rc" -eq 0 ] && [ -f reloc-undef.o ]; then obj_valid="yes"; fi
if [ "$obj_valid" = "no" ]; then
  report "RELOC-ARM64-05" "aarch64" "undefined symbol: assembler must succeed + object valid" "arm64-reloc-undef.s" \
    "$AS -o reloc-undef.o arm64-reloc-undef.s" "$as_rc" "0" "assembler failed (rc=$as_rc) — not a valid undefined-symbol test" "FAIL"
else
  # Require exactly the undefined U symbol type (not D), with anchored symbol name.
  has_undef="no"
  if $NM reloc-undef.o 2>/dev/null | grep -Eq '(^|[[:space:]])U missing_sym$'; then has_undef="yes"; fi
  if [ "$has_undef" = "no" ]; then
    report "RELOC-ARM64-05" "aarch64" "undefined symbol: object contains undefined 'missing_sym' (U type)" "arm64-reloc-undef.s" \
      "$NM reloc-undef.o" "1" "0" "undefined symbol 'missing_sym' not found in object" "FAIL"
  else
    ld_err=$($LD -o reloc-undef reloc-undef.o 2>&1); ld_rc=$?
    if [ "$ld_rc" -eq 0 ]; then
      report "RELOC-ARM64-05" "aarch64" "undefined symbol: linker must fail" "arm64-reloc-undef.s" \
        "$LD -o reloc-undef reloc-undef.o" "$ld_rc" "nonzero" "linker unexpectedly succeeded" "FAIL"
    else
      diag_ok="no"
      # Diagnostic must name the exact undefined symbol, not just contain it as a substring.
      # GNU ld emits `undefined reference to 'missing_sym'`; check for the symbol
      # followed by a closing quote or end of line.
      if printf '%s\n' "$ld_err" | grep -q "missing_sym'" || printf '%s\n' "$ld_err" | grep -q 'missing_sym$'; then diag_ok="yes"; fi
      report "RELOC-ARM64-05" "aarch64" "undefined symbol: assembler OK + object has U missing_sym + linker fails + diagnostic names symbol" "arm64-reloc-undef.s" \
        "$AS -o reloc-undef.o arm64-reloc-undef.s; $LD -o reloc-undef reloc-undef.o" "$ld_rc" "nonzero" "assembler rc=$as_rc object=yes undefined=missing_sym link_rc=$ld_rc diag_names_symbol=$diag_ok" "$([ "$diag_ok" = "yes" ] && echo PASS || echo FAIL)"
    fi
  fi
fi

TOTAL=$((FAIL_COUNT + BLOCKED_COUNT))
echo ""
log "== relocation validation complete: $PASS_COUNT passed, $FAIL_COUNT failure(s), $BLOCKED_COUNT blocked =="
if [ "$TOTAL" -gt 0 ]; then
  exit 1
else
  exit 0
fi
