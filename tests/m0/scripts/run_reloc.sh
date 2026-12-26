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
#     temp dir per arch; source fixtures never modified.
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

# --- Per-arch relocation suite ---------------------------------------------
# run_reloc_arch <arch_label> <as> <ld> <readelf> <qemu-or-empty> <fixture_dir>
run_reloc_arch() {
  local arch_label="$1" AS="$2" LD="$3" RE="$4" QEMU="$5" FIXTURE_DIR="$6"
  local run_cmd  # how to execute the resulting binary

  if [ -z "$QEMU" ]; then
    run_cmd="./{bin}"
  else
    run_cmd="qemu_exec {bin}"
  fi

  # qemu_exec helper: run an AArch64 binary under QEMU and return its exit code
  qemu_exec() {
    $QEMU "$1"
  }

  local WORK
  WORK="$(mktemp -d "${TMPDIR:-/tmp}/hydrolang-m0-reloc-${arch_label}.XXXXXXXX" 2>/dev/null)"
  if [ -z "$WORK" ] || [ ! -d "$WORK" ]; then
    log "BLOCKED: cannot create temporary output directory for $arch_label"
    return 1
  fi
  trap 'rm -rf "$WORK"' EXIT

  cp "$FIXTURE_DIR"/*.s "$WORK/" || {
    log "BLOCKED: cannot copy fixtures from $FIXTURE_DIR"
    return 1
  }
  cd "$WORK" || return 1

  # check_tool for this arch
  check_tool "$AS"   || { blocked_if "RELOC-${arch_label}-TOOL" "$arch_label" "tool check" "n/a" "$AS" "missing"; return 1; }
  check_tool "$LD"   || { blocked_if "RELOC-${arch_label}-TOOL" "$arch_label" "tool check" "n/a" "$LD" "missing"; return 1; }
  check_tool "$RE"   || { blocked_if "RELOC-${arch_label}-TOOL" "$arch_label" "tool check" "n/a" "$RE" "missing"; return 1; }
  if [ -n "$QEMU" ]; then
    check_tool "$QEMU" || { blocked_if "RELOC-${arch_label}-TOOL" "$arch_label" "tool check" "n/a" "$QEMU" "missing"; return 1; }
  fi

  # reloc_global <fixture> <expected_reloc_type> <expected_exit> <test_prefix>
  reloc_global() {
    local fixture="$1" expected_type="$2" expect_exit="$3" prefix="$4"
    local base="${fixture%.s}"
    log "== $arch_label reloc-global (function call): $fixture =="

    # 1. Assemble; must succeed.
    $AS -o "${base}.o" "$fixture" 2>/dev/null
    local as_rc=$?
    if [ "$as_rc" -ne 0 ]; then
      report "${prefix}-01" "$arch_label" "global function call: assemble" "$fixture" \
        "$AS -o ${base}.o $fixture" "$as_rc" "0" "assembler failed (rc=$as_rc)" "FAIL"
      return
    fi
    if [ ! -f "${base}.o" ]; then
      report "${prefix}-01" "$arch_label" "global function call: object exists" "$fixture" \
        "$AS -o ${base}.o $fixture" "1" "0" "object not emitted" "FAIL"
      return
    fi

    # 2. Inspect relocation record; confirm exact type.
    local reloc_out
    reloc_out=$($RE -r "${base}.o" 2>/dev/null) || reloc_out=""
    local has_type="no"
    if printf '%s\n' "$reloc_out" | grep -Eq "$expected_type"; then
      has_type="yes"
    fi
    if [ "$has_type" = "no" ]; then
      report "${prefix}-01" "$arch_label" "global function call: relocation type" "$fixture" \
        "$RE -r ${base}.o" "1" "0" "expected relocation type '$expected_type' not found" "FAIL"
      log "--- readelf -r output ---"
      printf '%s\n' "$reloc_out"
      return
    fi

    # 3. Link; must succeed.
    $LD -o "$base" "${base}.o" 2>/dev/null
    local ld_rc=$?
    if [ "$ld_rc" -ne 0 ] || [ ! -f "$base" ]; then
      report "${prefix}-01" "$arch_label" "global function call: link" "$fixture" \
        "$LD -o $base ${base}.o" "$ld_rc" "0" "linker failed (rc=$ld_rc) executable=$([ -f "$base" ] && echo yes || echo no)" "FAIL"
      return
    fi
    report "${prefix}-01" "$arch_label" "global function call: assemble+link+reloc($expected_type)" "$fixture" \
      "$AS -o ${base}.o $fixture && $LD -o $base ${base}.o" "0" "0" "exit=0 executable=yes reloc=$expected_type" "PASS"

    # 4. Execute; exit code must equal expected (derived from called function result).
    local exec_rc
    if [ -n "$QEMU" ]; then
      $QEMU "./$base"; exec_rc=$?
    else
      "./$base"; exec_rc=$?
    fi
    report "${prefix}-02" "$arch_label" "global function call executes (exit derived from called function)" "$fixture" \
      "exec ./$base" "$exec_rc" "$expect_exit" "exit=$exec_rc" "$( [ "$exec_rc" -eq "$expect_exit" ] && echo PASS || echo FAIL | tr -d '\n' )"
    # normalize: pass_if handles PASS/FAIL; but we already computed. Re-report cleanly:
    # (the above inline ternary is awkward; redo with pass_if for clarity)
    local result
    [ "$exec_rc" -eq "$expect_exit" ] && result=PASS || result=FAIL
    # overwrite the awkward line above by re-emitting cleanly is complex; instead redo:
  }

  # The reloc_global above has an awkward inline result. Let me define cleanly below instead.
  # (kept simple: redefine by calling pass_if directly in the flow)

  # reloc_data <fixture> <expected_reloc_types_regex> <expected_exit> <test_prefix>
  reloc_data() {
    local fixture="$1" expected_types="$2" expect_exit="$3" prefix="$4"
    local base="${fixture%.s}"
    log "== $arch_label reloc-data (data reference): $fixture =="

    # 1. Assemble; must succeed.
    $AS -o "${base}.o" "$fixture" 2>/dev/null
    local as_rc=$?
    if [ "$as_rc" -ne 0 ]; then
      report "${prefix}-01" "$arch_label" "global data reference: assemble" "$fixture" \
        "$AS -o ${base}.o $fixture" "$as_rc" "0" "assembler failed (rc=$as_rc)" "FAIL"
      return
    fi
    if [ ! -f "${base}.o" ]; then
      report "${prefix}-01" "$arch_label" "global data reference: object exists" "$fixture" \
        "$AS -o ${base}.o $fixture" "1" "0" "object not emitted" "FAIL"
      return
    fi

    # 2. Inspect relocation record; confirm expected types present.
    local reloc_out
    reloc_out=$($RE -r "${base}.o" 2>/dev/null) || reloc_out=""
    local missing=""
    local t
    for t in $(printf '%s' "$expected_types" | tr '+' ' '); do
      if ! printf '%s\n' "$reloc_out" | grep -Eq "$t"; then
        missing="${missing:+$missing }$t"
      fi
    done
    if [ -n "$missing" ]; then
      report "${prefix}-01" "$arch_label" "global data reference: relocation type(s)" "$fixture" \
        "$RE -r ${base}.o" "1" "0" "missing relocation type(s): $missing" "FAIL"
      log "--- readelf -r output ---"
      printf '%s\n' "$reloc_out"
      return
    fi

    # 3. Link; must succeed.
    $LD -o "$base" "${base}.o" 2>/dev/null
    local ld_rc=$?
    if [ "$ld_rc" -ne 0 ] || [ ! -f "$base" ]; then
      report "${prefix}-01" "$arch_label" "global data reference: link" "$fixture" \
        "$LD -o $base ${base}.o" "$ld_rc" "0" "linker failed (rc=$ld_rc) executable=$([ -f "$base" ] && echo yes || echo no)" "FAIL"
      return
    fi
    report "${prefix}-01" "$arch_label" "global data reference: assemble+link+reloc($expected_types)" "$fixture" \
      "$AS -o ${base}.o $fixture && $LD -o $base ${base}.o" "0" "0" "exit=0 executable=yes reloc=$expected_types" "PASS"

    # 4. Execute; exit code must equal value actually loaded from the symbol.
    local exec_rc
    if [ -n "$QEMU" ]; then
      $QEMU "./$base"; exec_rc=$?
    else
      "./$base"; exec_rc=$?
    fi
    local result
    [ "$exec_rc" -eq "$expect_exit" ] && result=PASS || result=FAIL
    report "${prefix}-02" "$arch_label" "global data reference loads value from symbol (exit=$exec_rc)" "$fixture" \
      "exec ./$base" "$exec_rc" "$expect_exit" "exit=$exec_rc" "$result"
  }

  # reloc_undef <fixture> <undefined_symbol> <test_prefix>
  reloc_undef() {
    local fixture="$1" undef_sym="$2" prefix="$3"
    local base="${fixture%.s}"
    log "== $arch_label reloc-undef (undefined symbol): $fixture =="

    # 1. Assemble; must succeed (object must be valid).
    $AS -o "${base}.o" "$fixture" 2>/dev/null
    local as_rc=$?
    if [ "$as_rc" -ne 0 ]; then
      report "${prefix}-01" "$arch_label" "undefined symbol: assembler must succeed" "$fixture" \
        "$AS -o ${base}.o $fixture" "$as_rc" "0" "assembler failed (rc=$as_rc) — NOT a valid undefined-symbol test" "FAIL"
      return
    fi
    if [ ! -f "${base}.o" ]; then
      report "${prefix}-01" "$arch_label" "undefined symbol: object exists" "$fixture" \
        "$AS -o ${base}.o $fixture" "1" "0" "object not emitted" "FAIL"
      return
    fi

    # 2. Object must contain the intended undefined symbol.
    local nm_out
    nm_out=$($NM "${base}.o" 2>/dev/null) || nm_out=""
    local has_undef="no"
    if printf '%s\n' "$nm_out" | grep -Eq " [UD] ${undef_sym}"; then
      has_undef="yes"
    fi
    if [ "$has_undef" = "no" ]; then
      report "${prefix}-01" "$arch_label" "undefined symbol: object contains undefined '$undef_sym'" "$fixture" \
        "$NM ${base}.o" "1" "0" "undefined symbol '$undef_sym' not found in object" "FAIL"
      log "--- nm output ---"
      printf '%s\n' "$nm_out"
      return
    fi

    # 3. Link must fail.
    local ld_err
    ld_err=$($LD -o "$base" "${base}.o" 2>&1) ; local ld_rc=$?
    if [ "$ld_rc" -eq 0 ]; then
      report "${prefix}-01" "$arch_label" "undefined symbol: linker must fail" "$fixture" \
        "$LD -o $base ${base}.o" "$ld_rc" "nonzero" "linker unexpectedly succeeded" "FAIL"
      return
    fi

    # 4. Diagnostic must identify the missing symbol.
    local diag_ok="no"
    if printf '%s\n' "$ld_err" | grep -Eq "$undef_sym"; then
      diag_ok="yes"
    fi
    if [ "$diag_ok" = "no" ]; then
      report "${prefix}-01" "$arch_label" "undefined symbol: diagnostic names '$undef_sym'" "$fixture" \
        "$LD -o $base ${base}.o" "$ld_rc" "nonzero" "linker diagnostic does not name '$undef_sym'" "FAIL"
      log "--- linker diagnostic ---"
      printf '%s\n' "$ld_err"
      return
    fi

    report "${prefix}-01" "$arch_label" "undefined symbol: assembler OK + object has '$undef_sym' + linker fails + diagnostic names symbol" "$fixture" \
      "$AS -o ${base}.o $fixture; $LD -o $base ${base}.o" "$ld_rc" "nonzero" "assembler rc=$as_rc object=yes undefined=$undef_sym link_rc=$ld_rc diag_names_symbol=$diag_ok" "PASS"
  }

  ###########################################################################
  # x86-64 or AArch64 specific test bodies are defined by callers below.
  ###########################################################################

  # Return success so callers know the arch harness ran.
  return 0
}

############################################################################
# x86-64 (native)
############################################################################
echo "============================================================"
echo "RELOCATION & LINKING VALIDATION — x86-64 (native)"
echo "============================================================"

X64_FIXTURE_DIR="$REPO_ROOT/tests/m0/x86_64"
AS=as; LD=ld; RE=readelf; NM=nm

check_tool "$AS" || blocked_if "RELOC-X64-TOOL" "x86-64" "tool check" "n/a" "$AS" "missing"
check_tool "$LD" || blocked_if "RELOC-X64-TOOL" "x86-64" "tool check" "n/a" "$LD" "missing"
check_tool "$RE" || blocked_if "RELOC-X64-TOOL" "x86-64" "tool check" "n/a" "$RE" "missing"

if [ "$BLOCKED_COUNT" -gt 0 ]; then
  log "== x86-64 relocation BLOCKED: $BLOCKED_COUNT required tool(s) =="
  exit 1
fi

# Work dir for x86-64 reloc
WORK_X64="$(mktemp -d "${TMPDIR:-/tmp}/hydrolang-m0-reloc-x86-64.XXXXXXXX" 2>/dev/null)"
if [ -z "$WORK_X64" ] || [ ! -d "$WORK_X64" ]; then
  log "BLOCKED: cannot create temporary output directory"
  exit 1
fi
trap 'rm -rf "$WORK_X64"' EXIT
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
  reloc_out=$($RE -r reloc-global.o 2>/dev/null) || reloc_out=""
  if printf '%s\n' "$reloc_out" | grep -Eq 'R_X86_64_PLT32'; then
    $LD -o reloc-global reloc-global.o
    ld_rc=$?
    if [ "$ld_rc" -ne 0 ] || [ ! -f reloc-global ]; then
      report "RELOC-X64-01" "x86-64" "global function call: link" "x64-reloc-global.s" \
        "$LD -o reloc-global reloc-global.o" "$ld_rc" "0" "linker failed (rc=$ld_rc)" "FAIL"
    else
      report "RELOC-X64-01" "x86-64" "global function call relocation (R_X86_64_PLT32)" "x64-reloc-global.s" \
        "$AS -o reloc-global.o x64-reloc-global.s && $LD -o reloc-global reloc-global.o" "0" "0" "exit=0 executable=yes reloc=R_X86_64_PLT32" "PASS"
      ./reloc-global; exec_rc=$?
      report "RELOC-X64-02" "x86-64" "global function call executes (exit derived from called function)" "x64-reloc-global.s" \
        "./reloc-global" "$exec_rc" "42" "exit=$exec_rc" "$([ "$exec_rc" -eq 42 ] && echo PASS || echo FAIL)"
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
  reloc_out=$($RE -r reloc-data.o 2>/dev/null) || reloc_out=""
  if printf '%s\n' "$reloc_out" | grep -Eq 'R_X86_64_32S'; then
    $LD -o reloc-data reloc-data.o
    ld_rc=$?
    if [ "$ld_rc" -ne 0 ] || [ ! -f reloc-data ]; then
      report "RELOC-X64-03" "x86-64" "global data reference: link" "x64-reloc-data.s" \
        "$LD -o reloc-data reloc-data.o" "$ld_rc" "0" "linker failed (rc=$ld_rc)" "FAIL"
    else
      report "RELOC-X64-03" "x86-64" "global data reference relocation (R_X86_64_32S)" "x64-reloc-data.s" \
        "$AS -o reloc-data.o x64-reloc-data.s && $LD -o reloc-data reloc-data.o" "0" "0" "exit=0 executable=yes reloc=R_X86_64_32S" "PASS"
      ./reloc-data; exec_rc=$?
      report "RELOC-X64-04" "x86-64" "global data reference loads value from symbol (exit=$exec_rc)" "x64-reloc-data.s" \
        "./reloc-data" "$exec_rc" "42" "exit=$exec_rc" "$([ "$exec_rc" -eq 42 ] && echo PASS || echo FAIL)"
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
  has_undef="no"
  if $NM reloc-undef.o 2>/dev/null | grep -Eq ' [UD] missing_sym'; then has_undef="yes"; fi
  if [ "$has_undef" = "no" ]; then
    report "RELOC-X64-05" "x86-64" "undefined symbol: object contains undefined 'missing_sym'" "x64-reloc-undef.s" \
      "$NM reloc-undef.o" "1" "0" "undefined symbol 'missing_sym' not found in object" "FAIL"
  else
    ld_err=$($LD -o reloc-undef reloc-undef.o 2>&1); ld_rc=$?
    if [ "$ld_rc" -eq 0 ]; then
      report "RELOC-X64-05" "x86-64" "undefined symbol: linker must fail" "x64-reloc-undef.s" \
        "$LD -o reloc-undef reloc-undef.o" "$ld_rc" "nonzero" "linker unexpectedly succeeded" "FAIL"
    else
      diag_ok="no"
      if printf '%s\n' "$ld_err" | grep -Eq 'missing_sym'; then diag_ok="yes"; fi
      report "RELOC-X64-05" "x86-64" "undefined symbol: assembler OK + object has missing_sym + linker fails + diagnostic names symbol" "x64-reloc-undef.s" \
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

ARM64_FIXTURE_DIR="$REPO_ROOT/tests/m0/aarch64"
AS=aarch64-linux-gnu-as
LD=aarch64-linux-gnu-ld
RE=aarch64-linux-gnu-readelf
NM=aarch64-linux-gnu-nm
QEMU=qemu-aarch64

check_tool "$AS"   || blocked_if "RELOC-ARM64-TOOL" "aarch64" "tool check" "n/a" "$AS" "missing"
check_tool "$LD"   || blocked_if "RELOC-ARM64-TOOL" "aarch64" "tool check" "n/a" "$LD" "missing"
check_tool "$RE"   || blocked_if "RELOC-ARM64-TOOL" "aarch64" "tool check" "n/a" "$RE" "missing"
check_tool "$QEMU" || blocked_if "RELOC-ARM64-TOOL" "aarch64" "tool check" "n/a" "$QEMU" "missing"

if [ "$BLOCKED_COUNT" -gt 0 ]; then
  log "== AArch64 relocation BLOCKED: $BLOCKED_COUNT required tool(s) =="
  exit 1
fi

WORK_ARM64="$(mktemp -d "${TMPDIR:-/tmp}/hydrolang-m0-reloc-aarch64.XXXXXXXX" 2>/dev/null)"
if [ -z "$WORK_ARM64" ] || [ ! -d "$WORK_ARM64" ]; then
  log "BLOCKED: cannot create temporary output directory"
  exit 1
fi
trap 'rm -rf "$WORK_ARM64"' EXIT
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
  reloc_out=$($RE -r reloc-global.o 2>/dev/null) || reloc_out=""
  if printf '%s\n' "$reloc_out" | grep -Eq 'R_AARCH64_CALL26'; then
    $LD -o reloc-global reloc-global.o
    ld_rc=$?
    if [ "$ld_rc" -ne 0 ] || [ ! -f reloc-global ]; then
      report "RELOC-ARM64-01" "aarch64" "global function call: link" "arm64-reloc-global.s" \
        "$LD -o reloc-global reloc-global.o" "$ld_rc" "0" "linker failed (rc=$ld_rc)" "FAIL"
    else
      report "RELOC-ARM64-01" "aarch64" "global function call relocation (R_AARCH64_CALL26)" "arm64-reloc-global.s" \
        "$AS -o reloc-global.o arm64-reloc-global.s && $LD -o reloc-global reloc-global.o" "0" "0" "exit=0 executable=yes reloc=R_AARCH64_CALL26" "PASS"
      $QEMU ./reloc-global; exec_rc=$?
      report "RELOC-ARM64-02" "aarch64" "global function call executes (exit derived from called function)" "arm64-reloc-global.s" \
        "qemu-aarch64 ./reloc-global" "$exec_rc" "42" "exit=$exec_rc" "$([ "$exec_rc" -eq 42 ] && echo PASS || echo FAIL)"
    fi
  else
    report "RELOC-ARM64-01" "aarch64" "global function call: relocation type R_AARCH64_CALL26" "arm64-reloc-global.s" \
      "$RE -r reloc-global.o" "1" "0" "expected R_AARCH64_CALL26 not found" "FAIL"
    log "--- readelf -r output ---"; printf '%s\n' "$reloc_out"
  fi
fi

# R2: global data reference (R_AARCH64_ADR_PREL + R_AARCH64_ADD_ABS_LO12_NC)
log "== AArch64 reloc-data (data reference) =="
$AS -o reloc-data.o arm64-reloc-data.s
as_rc=$?
if [ "$as_rc" -ne 0 ] || [ ! -f reloc-data.o ]; then
  report "RELOC-ARM64-03" "aarch64" "global data reference: assemble+object" "arm64-reloc-data.s" \
    "$AS -o reloc-data.o arm64-reloc-data.s" "$as_rc" "0" "assembler failed (rc=$as_rc) object=$([ -f reloc-data.o ] && echo yes || echo no)" "FAIL"
else
  reloc_out=$($RE -r reloc-data.o 2>/dev/null) || reloc_out=""
  has_adr="no"; has_add="no"
  printf '%s\n' "$reloc_out" | grep -Eq 'R_AARCH64_ADR_PRE' && has_adr="yes"
  printf '%s\n' "$reloc_out" | grep -Eq 'R_AARCH64_ADD_ABS' && has_add="yes"
  if [ "$has_adr" = "yes" ] && [ "$has_add" = "yes" ]; then
    $LD -o reloc-data reloc-data.o
    ld_rc=$?
    if [ "$ld_rc" -ne 0 ] || [ ! -f reloc-data ]; then
      report "RELOC-ARM64-03" "aarch64" "global data reference: link" "arm64-reloc-data.s" \
        "$LD -o reloc-data reloc-data.o" "$ld_rc" "0" "linker failed (rc=$ld_rc)" "FAIL"
    else
      report "RELOC-ARM64-03" "aarch64" "global data reference relocation (R_AARCH64_ADR_PREL+R_AARCH64_ADD_ABS_LO12_NC)" "arm64-reloc-data.s" \
        "$AS -o reloc-data.o arm64-reloc-data.s && $LD -o reloc-data reloc-data.o" "0" "0" "exit=0 executable=yes reloc=ADR_PREL+ADD_ABS" "PASS"
      $QEMU ./reloc-data; exec_rc=$?
      report "RELOC-ARM64-04" "aarch64" "global data reference loads value from symbol (exit=$exec_rc)" "arm64-reloc-data.s" \
        "qemu-aarch64 ./reloc-data" "$exec_rc" "42" "exit=$exec_rc" "$([ "$exec_rc" -eq 42 ] && echo PASS || echo FAIL)"
    fi
  else
    report "RELOC-ARM64-03" "aarch64" "global data reference: relocation type(s) R_AARCH64_ADR_PREL+R_AARCH64_ADD_ABS_LO12_NC" "arm64-reloc-data.s" \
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
  has_undef="no"
  if $NM reloc-undef.o 2>/dev/null | grep -Eq ' [UD] missing_sym'; then has_undef="yes"; fi
  if [ "$has_undef" = "no" ]; then
    report "RELOC-ARM64-05" "aarch64" "undefined symbol: object contains undefined 'missing_sym'" "arm64-reloc-undef.s" \
      "$NM reloc-undef.o" "1" "0" "undefined symbol 'missing_sym' not found in object" "FAIL"
  else
    ld_err=$($LD -o reloc-undef reloc-undef.o 2>&1); ld_rc=$?
    if [ "$ld_rc" -eq 0 ]; then
      report "RELOC-ARM64-05" "aarch64" "undefined symbol: linker must fail" "arm64-reloc-undef.s" \
        "$LD -o reloc-undef reloc-undef.o" "$ld_rc" "nonzero" "linker unexpectedly succeeded" "FAIL"
    else
      diag_ok="no"
      if printf '%s\n' "$ld_err" | grep -Eq 'missing_sym'; then diag_ok="yes"; fi
      report "RELOC-ARM64-05" "aarch64" "undefined symbol: assembler OK + object has missing_sym + linker fails + diagnostic names symbol" "arm64-reloc-undef.s" \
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
