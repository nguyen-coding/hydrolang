#!/usr/bin/env bash
# Hydrolang M0 test harness — AArch64 cross-toolchain probes (QEMU user-mode).
#
# Design goals (M0 closure requirements):
#   * PASS only when the actual observed result matches the expected result.
#   * FAIL whenever an operation unexpectedly fails or produces a wrong result.
#   * BLOCKED when a required dependency/prerequisite is unavailable.
#   * Every assembler/linker/inspection/execution result captured independently.
#   * Portable: repo root resolved from this script's own location; no
#     hardcoded workspace/home paths; works from any working directory.
#   * Reproducible: all build outputs live in an isolated temp dir; source
#     fixtures are never modified; temp dir cleaned on exit.
set -u

ARCH="aarch64"
AS="aarch64-linux-gnu-as"
LD="aarch64-linux-gnu-ld"
READELF="aarch64-linux-gnu-readelf"
NM="aarch64-linux-gnu-nm"
OBJDUMP="aarch64-linux-gnu-objdump"
QEMU="qemu-aarch64"

# --- Path resolution (portable; no hardcoded workspace paths) -------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
FIXTURE_DIR="$REPO_ROOT/tests/m0/aarch64"

if [ ! -d "$FIXTURE_DIR" ]; then
  printf 'BLOCKED: fixture directory not found: %s\n' "$FIXTURE_DIR" >&2
  exit 1
fi

# --- Isolated output directory (cleaned automatically on exit) ------------
WORK="$(mktemp -d "${TMPDIR:-/tmp}/hydrolang-m0-aarch64.XXXXXXXX" 2>/dev/null)"
if [ -z "$WORK" ] || [ ! -d "$WORK" ]; then
  printf 'BLOCKED: cannot create temporary output directory\n' >&2
  exit 1
fi
trap 'rm -rf "$WORK"' EXIT
trap 'rm -rf "$WORK"; exit 130' INT
trap 'rm -rf "$WORK"; exit 143' TERM

# Copy fixtures into the temp dir so generated .o/executables never pollute
# the source tree and stale artifacts can never be mistaken for fresh ones.
cp "$FIXTURE_DIR"/*.s "$WORK/" || {
  printf 'BLOCKED: cannot copy fixtures from %s\n' "$FIXTURE_DIR" >&2
  exit 1
}
cd "$WORK" || exit 1

FAIL_COUNT=0
BLOCKED_COUNT=0
PASS_COUNT=0

log() { printf '%s\n' "$*"; }

# report <test_id> <input> <cmd> <exit_status> <expected_exit> <actual_detail> <result>
report() {
  local test_id="$1" input="$2" cmd="$3" exit_status="$4" expected_exit="$5" actual="$6" result="$7"
  log "------------------------------------------------------------"
  log "Test ID      : $test_id"
  log "Architecture : $ARCH"
  log "Input file   : $input"
  log "Command      : $cmd"
  log "Exit status  : $exit_status"
  log "Expected exit: $expected_exit"
  log "Actual       : $actual"
  log "Result       : $result"
  log "------------------------------------------------------------"
  case "$result" in
    PASS)   PASS_COUNT=$((PASS_COUNT + 1));;
    FAIL)   FAIL_COUNT=$((FAIL_COUNT + 1));;
    BLOCKED) BLOCKED_COUNT=$((BLOCKED_COUNT + 1));;
  esac
}

# pass_if <test_id> <input> <cmd> <actual_exit> <expected_exit> <actual_detail>
pass_if() {
  local test_id="$1" input="$2" cmd="$3" actual_exit="$4" expected_exit="$5" actual_detail="$6"
  local result
  if [ "$actual_exit" -eq "$expected_exit" ]; then
    result="PASS"
  else
    result="FAIL"
  fi
  report "$test_id" "$input" "$cmd" "$actual_exit" "$expected_exit" "$actual_detail" "$result"
}

# blocked_if <test_id> <input> <cmd> <reason>
blocked_if() {
  local test_id="$1" input="$2" cmd="$3" reason="$4"
  BLOCKED_COUNT=$((BLOCKED_COUNT + 1))
  report "$test_id" "$input" "$cmd" "n/a" "n/a" "BLOCKED: $reason" "BLOCKED"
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

# --- Tool availability checks ---------------------------------------------
log "== Tool availability checks =="
check_tool "$AS"    || blocked_if "ARM64-TOOL"   "n/a" "$AS"   "missing"
check_tool "$LD"    || blocked_if "ARM64-TOOL"   "n/a" "$LD"   "missing"
check_tool "$READELF" || blocked_if "ARM64-TOOL" "n/a" "$READELF" "missing"
check_tool "$NM"    || blocked_if "ARM64-TOOL"   "n/a" "$NM"   "missing"
check_tool "$OBJDUMP" || blocked_if "ARM64-TOOL" "n/a" "$OBJDUMP" "missing"
check_tool "$QEMU"  || blocked_if "ARM64-TOOL"   "n/a" "$QEMU"  "missing"

if [ "$BLOCKED_COUNT" -gt 0 ]; then
  log "== AArch64 harness BLOCKED: $BLOCKED_COUNT required tool(s) missing =="
  exit 1
fi

# --- ARM64-01: Cross-assembler availability --------------------------------
log "== ARM64-01 Cross-assembler availability =="
$AS --version >/dev/null 2>&1
as_ver_rc=$?
if [ "$as_ver_rc" -ne 0 ]; then
  blocked_if "ARM64-01" "arm64-base.s" "$AS --version" "as --version failed (rc=$as_ver_rc)"
else
  $AS -o arm64-base.o arm64-base.s
  as_rc=$?
  if [ -f arm64-base.o ]; then obj_exists=yes; else obj_exists=no; fi
  # Fold object existence into the PASS judgment.
  obj_check_rc=0
  [ "$as_rc" -eq 0 ] && [ "$obj_exists" = "yes" ] || obj_check_rc=1
  pass_if "ARM64-01" "arm64-base.s" "$AS -o arm64-base.o arm64-base.s" "$obj_check_rc" "0" "exit=$as_rc object=$obj_exists"
fi

# --- ARM64-02: Object format (ELF64 / AArch64 / REL) -----------------------
log "== ARM64-02 Object format =="
obj_hdr=$($READELF -h arm64-base.o 2>/dev/null) || obj_hdr=""
elf_line=$(printf '%s\n' "$obj_hdr" | grep -E '^  Class:' | head -1)
data_line=$(printf '%s\n' "$obj_hdr" | grep -E '^  Data:' | head -1)
mach_line=$(printf '%s\n' "$obj_hdr" | grep -E '^  Machine:' | head -1)
type_line=$(printf '%s\n' "$obj_hdr" | grep -E '^  Type:' | head -1)
rc=0
# Verify exact values, not mere presence.
case "$elf_line" in *ELF64*) ;; *) rc=1;; esac
case "$data_line" in *little*endian*) ;; *) rc=1;; esac
case "$mach_line" in *AArch64*) ;; *) rc=1;; esac
case "$type_line" in *REL*) ;; *) rc=1;; esac
[ -n "$elf_line" ] && [ -n "$data_line" ] && [ -n "$mach_line" ] && [ -n "$type_line" ] || rc=1
pass_if "ARM64-02" "arm64-base.o" "readelf -h arm64-base.o" "$rc" "0" "Class:${elf_line:-<missing>} Data:${data_line:-<missing>} Machine:${mach_line:-<missing>} Type:${type_line:-<missing>}"

# --- ARM64-03: Cross-linker (static non-PIE, no libc) ----------------------
log "== ARM64-03 Cross-linker (static non-PIE, no libc) =="
$LD -o arm64-base arm64-base.o
ld_rc=$?
# Fold executable existence into the PASS judgment.
exe_check_rc=0
[ "$ld_rc" -eq 0 ] && [ -f arm64-base ] || exe_check_rc=1
pass_if "ARM64-03" "arm64-base.o" "$LD -o arm64-base arm64-base.o" "$exe_check_rc" "0" "exit=$ld_rc executable=$([ -f arm64-base ] && echo yes || echo no)"

# --- ARM64-04: Executable inspection (header/entry/prog/sections/symbols) ---
log "== ARM64-04 Executable inspection =="
exe_hdr=$($READELF -h arm64-base 2>/dev/null) || exe_hdr=""
entry_line=$(printf '%s\n' "$exe_hdr" | grep -E '^  Entry point address:' | head -1)
entry_val=$(printf '%s\n' "$entry_line" | sed -n 's/.*Entry point address:[[:space:]]*//p' | head -1)
prog_present="no"; [ -n "$exe_hdr" ] && $READELF -l arm64-base >/dev/null 2>&1 && prog_present="yes"
sec_present="no"; [ -n "$exe_hdr" ] && $READELF -S arm64-base >/dev/null 2>&1 && sec_present="yes"
sym_present="no"; $NM arm64-base >/dev/null 2>&1 && sym_present="yes"
# Verify _start symbol specifically (not just any symbols).
start_present="no"; $NM arm64-base 2>/dev/null | grep -Eq ' T _start' && start_present="yes"
rc=0
# Entry point must be present and non-zero.
[ -n "$entry_val" ] || rc=1
[ "$entry_val" != "0x0" ] || rc=1
# All mandatory properties must be present.
[ "$prog_present" = "yes" ] || rc=1
[ "$sec_present" = "yes" ] || rc=1
[ "$sym_present" = "yes" ] || rc=1
[ "$start_present" = "yes" ] || rc=1
pass_if "ARM64-04" "arm64-base" "readelf -h/-l/-S/nm arm64-base" "$rc" "0" "Entry:${entry_val:-<missing>} prog=$prog_present sections=$sec_present symbols=$sym_present _start=$start_present"

# --- ARM64-05: Execution via QEMU (exit 42) ---------------------------------
log "== ARM64-05 Execution under qemu-aarch64 (exit 42) =="
$QEMU ./arm64-base; rc=$?
pass_if "ARM64-05" "arm64-base" "qemu-aarch64 ./arm64-base" "$rc" "42" "exit=$rc"

# --- ARM64-06: ABI probes ----------------------------------------------------
run_abi() {
  # run_abi <name> <src> <expected_exit>
  local name="$1" src="$2" expect_exit="$3"
  log "== ARM64-06 ABI probe: $name =="
  $AS -o "${name}.o" "$src" 2>/dev/null
  as_rc=$?
  if [ "$as_rc" -ne 0 ]; then
    report "ARM64-06-$name" "$src" "as" "$as_rc" "$expect_exit" "assembler failed (rc=$as_rc)" "FAIL"
    return
  fi
  $LD -o "${name}" "${name}.o" 2>/dev/null
  ld_rc=$?
  if [ "$ld_rc" -ne 0 ]; then
    report "ARM64-06-$name" "$src" "ld" "$ld_rc" "$expect_exit" "linker failed (rc=$ld_rc)" "FAIL"
    return
  fi
  $QEMU "./${name}"; rc=$?
  pass_if "ARM64-06-$name" "$src" "as+ld+qemu-aarch64 ./$name" "$rc" "$expect_exit" "exit=$rc"
}

run_abi arg-ret      arm64-arg-ret.s   42
run_abi stack        arm64-stack.s     42
run_abi callee_saved arm64-calleesaved.s 42
run_abi align        arm64-align.s     42
run_abi trunc        arm64-trunc.s     44

# --- ARM64-07: Stack argument location (disassembly verification) ------------
# AAPCS64: 9th integer-class argument is at [sp] at callee entry (the caller
# stores it at [sp] before the bl; the callee finds [sp] == the 9th argument
# because AAPCS64 passes args 1-8 in x0-x7 and the 9th on the stack).
log "== ARM64-07 Stack argument location (disassembly) =="
$AS -o arm64-stack.o arm64-stack.s
as_rc=$?
if [ "$as_rc" -ne 0 ]; then
  report "ARM64-07" "arm64-stack.s" "aarch64-linux-gnu-as -o arm64-stack.o arm64-stack.s" "$as_rc" "0" "assembler failed (rc=$as_rc)" "FAIL"
else
  $OBJDUMP -d arm64-stack.o > arm64-stack.dis 2>/dev/null
  od_rc=$?
  stack_ref="no"
  if [ "$od_rc" -eq 0 ] && grep -Eq 'ldr.*\[sp\]' arm64-stack.dis; then
    stack_ref="yes"
  fi
  # Pass/fail depends on the stack reference being FOUND (stack_ref=yes),
  # not merely on objdump running.
  stack_check_rc=0
  [ "$od_rc" -eq 0 ] && [ "$stack_ref" = "yes" ] || stack_check_rc=1
  pass_if "ARM64-07" "arm64-stack.s" "objdump -d arm64-stack.o | grep ldr.*\[sp\]" "$stack_check_rc" "0" "objdump_rc=$od_rc stack_ref=$stack_ref"
fi

TOTAL=$((FAIL_COUNT + BLOCKED_COUNT))
log "== AArch64 harness complete: $PASS_COUNT passed, $FAIL_COUNT failure(s), $BLOCKED_COUNT blocked =="
if [ "$TOTAL" -gt 0 ]; then
  exit 1
else
  exit 0
fi
