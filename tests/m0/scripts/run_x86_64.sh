#!/usr/bin/env bash
# Hydrolang M0 test harness — x86-64 native probes
set -u

ARCH="x86_64"
AS="as"
LD="ld"
READELF="readelf"
NM="nm"
FAIL_COUNT=0
BLOCKED_COUNT=0

log() { printf '%s\n' "$*"; }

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
}

# pass_if <test_id> <input> <cmd> <actual_exit> <expected_exit> <actual_detail>
pass_if() {
  local test_id="$1" input="$2" cmd="$3" actual_exit="$4" expected_exit="$5" actual_detail="$6"
  local result
  if [ "$actual_exit" -eq "$expected_exit" ]; then
    result="PASS"
  else
    result="FAIL"
    FAIL_COUNT=$((FAIL_COUNT + 1))
  fi
  report "$test_id" "$input" "$cmd" "$actual_exit" "$expected_exit" "$actual_detail" "$result"
}

# blocked_if <test_id> <input> <cmd> <reason>
blocked_if() {
  local test_id="$1" input="$2" cmd="$3" reason="$4"
  BLOCKED_COUNT=$((BLOCKED_COUNT + 1))
  report "$test_id" "$input" "$cmd" "n/a" "n/a" "BLOCKED: $reason" "BLOCKED"
}

# check_tool <tool> -> returns 0 if available, reports BLOCKED and returns 1 if missing
check_tool() {
  local tool="$1"
  if ! command -v "$tool" >/dev/null 2>&1; then
    log "BLOCKED: required tool '$tool' not found on PATH"
    return 1
  fi
  return 0
}

WORK="$(pwd)/tests/m0/x86_64"
cd "$WORK" || { log "BLOCKED: cannot cd to $WORK"; exit 1; }

# --- Tool availability checks ----------------------------------------------
log "== Tool availability checks =="
check_tool "$AS"   || blocked_if "X64-TOOL" "n/a" "$AS" "missing"
check_tool "$LD"   || blocked_if "X64-TOOL" "n/a" "$LD" "missing"
check_tool "$READELF" || blocked_if "X64-TOOL" "n/a" "$READELF" "missing"
check_tool "$NM"   || blocked_if "X64-TOOL" "n/a" "$NM" "missing"

if [ "$BLOCKED_COUNT" -gt 0 ]; then
  log "== x86-64 harness BLOCKED: $BLOCKED_COUNT required tool(s) missing =="
  cd /data/home/hydrolang || exit 1
  exit 1
fi

# --- X64-01: Assembler availability ---------------------------------------
log "== X64-01 Assembler availability =="
$AS --version >/dev/null 2>&1 || { blocked_if "X64-01" "x64-base.s" "$AS --version" "as --version failed"; exit 1; }
$AS -o x64-base.o x64-base.s
rc=$?
pass_if "X64-01" "x64-base.s" "$AS -o x64-base.o x64-base.s" "$rc" "0" "exit=$rc object=$([ -f x64-base.o ] && echo yes || echo no)"

# --- X64-02: Object format ------------------------------------------------
log "== X64-02 Object format =="
obj_hdr=$($READELF -h x64-base.o 2>/dev/null)
elf_line=$(printf '%s\n' "$obj_hdr" | grep -E '^  Class:' | head -1)
mach_line=$(printf '%s\n' "$obj_hdr" | grep -E '^  Machine:' | head -1)
type_line=$(printf '%s\n' "$obj_hdr" | grep -E '^  Type:' | head -1)
rc=0
[ -n "$elf_line" ] && [ -n "$mach_line" ] && [ -n "$type_line" ] || rc=1
pass_if "X64-02" "x64-base.o" "readelf -h x64-base.o" "$rc" "0" "Class:$elf_line Machine:$mach_line Type:$type_line"

# --- X64-03: Linker -------------------------------------------------------
log "== X64-03 Linker (static non-PIE, no libc) =="
$LD -o x64-base x64-base.o
rc=$?
pass_if "X64-03" "x64-base.o" "$LD -o x64-base x64-base.o" "$rc" "0" "exit=$rc executable=$([ -f x64-base ] && echo yes || echo no)"

# --- X64-04: Executable inspection ----------------------------------------
log "== X64-04 Executable inspection =="
exe_hdr=$($READELF -h x64-base 2>/dev/null)
entry_line=$(printf '%s\n' "$exe_hdr" | grep -E '^  Entry point address:' | head -1)
prog_present=$($READELF -l x64-base >/dev/null 2>&1 && echo yes || echo no)
sec_present=$($READELF -S x64-base >/dev/null 2>&1 && echo yes || echo no)
sym_present=$($NM x64-base >/dev/null 2>&1 && echo yes || echo no)
rc=0
[ -n "$entry_line" ] || rc=1
pass_if "X64-04" "x64-base" "readelf -h/-l/-S/nm x64-base" "$rc" "0" "Entry:$entry_line prog=$prog_present sections=$sec_present symbols=$sym_present"

# --- X64-05: Native execution ---------------------------------------------
log "== X64-05 Native execution (exit 42) =="
./x64-base; rc=$?
pass_if "X64-05" "x64-base" "./x64-base" "$rc" "42" "exit=$rc"

# --- X64-06 ABI probes ----------------------------------------------------
run_abi() {
  local name="$1" src="$2" expect_exit="$3"
  log "== X64-06 ABI probe: $name =="
  $AS -o "${name}.o" "$src" 2>/dev/null
  as_rc=$?
  if [ "$as_rc" -ne 0 ]; then
    FAIL_COUNT=$((FAIL_COUNT + 1))
    report "X64-06-$name" "$src" "as" "$as_rc" "$expect_exit" "as failed" "FAIL"
    return
  fi
  $LD -o "${name}" "${name}.o" 2>/dev/null
  ld_rc=$?
  if [ "$ld_rc" -ne 0 ]; then
    FAIL_COUNT=$((FAIL_COUNT + 1))
    report "X64-06-$name" "$src" "ld" "$ld_rc" "$expect_exit" "ld failed" "FAIL"
    return
  fi
  ./"${name}"; rc=$?
  pass_if "X64-06-$name" "$src" "as+ld+./$name" "$rc" "$expect_exit" "exit=$rc"
}

run_abi arg-ret      x64-arg-ret.s   42
run_abi stack        x64-stack.s     42
run_abi callee_saved x64-calleesaved.s 42
run_abi align        x64-align.s     42
run_abi trunc        x64-trunc.s     44

cd /data/home/hydrolang || exit 1
TOTAL=$((FAIL_COUNT + BLOCKED_COUNT))
log "== x86-64 harness complete: $FAIL_COUNT failure(s), $BLOCKED_COUNT blocked =="
if [ "$TOTAL" -gt 0 ]; then
  exit 1
else
  exit 0
fi
