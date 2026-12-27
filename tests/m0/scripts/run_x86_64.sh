#!/usr/bin/env bash
# Hydrolang M0 test harness — x86-64 native (System V AMD64) probes.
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
#   * Argument-driven validation mode: when invoked with an executable file
#     (and optional arch) as the sole argument, runs the strict ELF executable
#     contract on that file and exits with the validation result. Used by
#     end-to-end negative testing to prove malformed executables are rejected.
set -u

ARCH="x86-64"
AS="as"
LD="ld"
READELF="readelf"
NM="nm"
OBJDUMP="objdump"

# --- Path resolution (portable; no hardcoded workspace paths) ----------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
FIXTURE_DIR="$REPO_ROOT/tests/m0/x86_64"

if [ ! -d "$FIXTURE_DIR" ]; then
  printf 'BLOCKED: fixture directory not found: %s\n' "$FIXTURE_DIR" >&2
  exit 1
fi

# --- ELF validation helpers --------------------------------------------------
# elf_get <file> <label> -> value after the first colon on the readelf -h line
# matching <label>. Empty string when the field is absent.
elf_get() {
  local file="$1" label="$2"
  readelf -h "$file" 2>/dev/null | grep -F "$label:" | head -1 | sed 's/^[^:]*:[[:space:]]*//'
}

# normalize_hex <hex> -> lowercase, no 0x prefix, no leading zeros ("0" for zero)
normalize_hex() {
  local h="$1"
  h="${h#0x}"; h="${h#0X}"
  h=$(printf '%s' "$h" | tr 'A-F' 'a-f')
  while [ "${h#0}" != "$h" ] && [ -n "$h" ]; do h="${h#0}"; done
  [ -z "$h" ] && h=0
  printf '%s' "$h"
}

# validate_executable <file> <arch>
# Strict ELF executable contract for static non-PIE fixtures.
# Returns 0 only when every check passes; echoes a detail line.
# Checks: ELF class/data/machine/type, entry point present+nonzero, program
# headers (LOAD segment, entry inside an executable LOAD segment, no PT_INTERP,
# no PT_DYNAMIC), required section .text, _start symbol defined (type T), and
# entry point == _start address.
validate_executable() {
  local file="$1" arch="$2"
  local hdr elf_line data_line mach_line type_line entry_val
  local detail="" rc=0
  fail() { detail="${detail}$1; "; rc=1; }

  hdr=$(readelf -h "$file" 2>/dev/null) || { echo "FAIL: readelf -h failed for $file"; return 1; }
  [ -n "$hdr" ] || { echo "FAIL: empty ELF header for $file"; return 1; }

  elf_line=$(elf_get "$file" "Class")
  data_line=$(elf_get "$file" "Data")
  mach_line=$(elf_get "$file" "Machine")
  type_line=$(elf_get "$file" "Type")
  entry_val=$(elf_get "$file" "Entry point address")

  [ -n "$elf_line" ] || fail "ELF class missing"
  [ "$elf_line" = "ELF64" ] || fail "ELF class is '$elf_line', expected ELF64"
  [ -n "$data_line" ] || fail "ELF data encoding missing"
  case "$data_line" in *little*endian*) ;; *) fail "ELF data encoding is '$data_line', expected little-endian";; esac
  [ -n "$mach_line" ] || fail "ELF machine missing"
  case "$arch" in
    x86-64) case "$mach_line" in *X86-64*) ;; *) fail "ELF machine is '$mach_line', expected Advanced Micro Devices X86-64";; esac ;;
    *) fail "unsupported arch label '$arch'" ;;
  esac
  [ -n "$type_line" ] || fail "ELF type missing"
  case "$type_line" in EXEC*) ;; *) fail "ELF type is '$type_line', expected EXEC (Executable file)";; esac
  [ -n "$entry_val" ] || fail "entry point address missing"
  [ -n "$entry_val" ] && [ "$(normalize_hex "$entry_val")" != "0" ] || fail "entry point address is zero/missing ('$entry_val')"

  # --- Program headers ---
  local prog_wide load_lines exec_seg_has_entry=no
  prog_wide=$(readelf -l -W "$file" 2>/dev/null) || { fail "readelf -l failed"; }
  [ -n "$prog_wide" ] || fail "no program headers (e_phnum=0 or corrupt ELF)"
  if [ -n "$prog_wide" ]; then
    load_lines=$(printf '%s\n' "$prog_wide" | grep -E '^[[:space:]]*LOAD[[:space:]]')
    [ -n "$load_lines" ] || fail "no LOAD program segment"
    printf '%s\n' "$prog_wide" | grep -Eq '^[[:space:]]*INTERP[[:space:]]' && fail "unexpected PT_INTERP (dynamic loader present)"
    printf '%s\n' "$prog_wide" | grep -Eq '^[[:space:]]*DYNAMIC[[:space:]]' && fail "unexpected PT_DYNAMIC (dynamic segment present)"
    if [ -n "$entry_val" ] && [ -n "$load_lines" ]; then
      local ev
      ev=$(normalize_hex "$entry_val")
      exec_seg_has_entry="no"
      local line seg
      while IFS= read -r line; do
        [ -z "$line" ] && continue
        seg=(); read -ra seg <<< "$line"
        [ "${seg[0]:-}" = "LOAD" ] || continue
        local vv sv flags
        vv=$(normalize_hex "${seg[2]:-}")
        sv=$(normalize_hex "${seg[4]:-}")
        flags="${seg[6]:-} ${seg[7]:-}"
        case "$flags" in *E*) ;; *) continue;; esac
        if [ -n "$ev" ] && [ -n "$vv" ] && [ -n "$sv" ] \
          && [ $(( 16#$ev )) -ge $(( 16#$vv )) ] \
          && [ $(( 16#$ev )) -lt $(( 16#$vv + 16#$sv )) ]; then
          exec_seg_has_entry="yes"
        fi
      done <<< "$load_lines"
      [ "$exec_seg_has_entry" = "yes" ] || fail "entry point $entry_val not inside an executable LOAD segment"
    fi
  fi

  # --- Required sections ---
  local sec
  sec=$(readelf -S "$file" 2>/dev/null) || { fail "readelf -S failed"; }
  if [ -n "$sec" ]; then
    printf '%s\n' "$sec" | grep -Eq '(^|[[:space:]])\.text([[:space:]]|$)' || fail "required section .text missing"
  fi

  # --- _start symbol and entry == _start ---
  local nm_out start_addr start_type
  nm_out=$(nm "$file" 2>/dev/null) || { fail "nm failed"; }
  start_addr=""; start_type=""
  if [ -n "$nm_out" ]; then
    start_addr=$(printf '%s\n' "$nm_out" | awk '$NF == "_start" { print $1; exit }')
    start_type=$(printf '%s\n' "$nm_out" | awk '$NF == "_start" { print $2; exit }')
  fi
  [ -n "$start_addr" ] || fail "_start symbol missing from symbol table"
  [ -n "$start_type" ] && [ "$start_type" = "T" ] || fail "_start is not a defined code symbol (type '$start_type')"
  if [ -n "$entry_val" ] && [ -n "$start_addr" ]; then
    [ "$(normalize_hex "$entry_val")" = "$(normalize_hex "$start_addr")" ] || fail "entry point $entry_val does not match _start address $start_addr"
  fi

  if [ "$rc" -eq 0 ]; then
    echo "PASS: Class=$elf_line Data=${data_line%% *} Machine=$mach_line Type=${type_line%% (*} Entry=$entry_val _start=$start_addr prog-headers=yes sections=yes"
  else
    echo "FAIL: $detail"
  fi
  return $rc
}

# --- Argument-driven single-executable validation mode -----------------------
# Invoked as: run_x86_64.sh <executable-file> [arch]
# Resolves the file against the caller's working directory (before cd into the
# isolated WORK dir), validates it with the strict ELF contract, and exits with
# the validation result. A missing file is a validation FAIL (missing executable
# output). Used by end-to-end negative testing; the normal suite mode (no
# arguments) runs the full X64-01..X64-07 probe set.
if [ $# -ge 1 ]; then
  if [ -f "$1" ]; then
    VALIDATE_FILE="$(cd "$(dirname "$1")" 2>/dev/null && pwd)/$(basename "$1")"
    VALIDATE_ARCH="${2:-x86-64}"
    validate_executable "$VALIDATE_FILE" "$VALIDATE_ARCH"
    exit $?
  else
    echo "FAIL: executable file not found: $1"
    exit 1
  fi
fi

# --- Isolated output directory (cleaned automatically on exit) ---------------
WORK="$(mktemp -d "${TMPDIR:-/tmp}/hydrolang-m0-x86-64.XXXXXXXX" 2>/dev/null)"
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
# Note: BLOCKED_COUNT is incremented by report() for the BLOCKED result;
# do not increment here to avoid double-counting.
blocked_if() {
  local test_id="$1" input="$2" cmd="$3" reason="$4"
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

# --- Tool availability checks ------------------------------------------------
log "== Tool availability checks =="
check_tool "$AS"    || blocked_if "X64-TOOL-as"   "n/a" "$AS"   "missing"
check_tool "$LD"    || blocked_if "X64-TOOL-ld"   "n/a" "$LD"   "missing"
check_tool "$READELF" || blocked_if "X64-TOOL-readelf" "n/a" "$READELF" "missing"
check_tool "$NM"    || blocked_if "X64-TOOL-nm"   "n/a" "$NM"   "missing"
check_tool "$OBJDUMP" || blocked_if "X64-TOOL-objdump" "n/a" "$OBJDUMP" "missing"

if [ "$BLOCKED_COUNT" -gt 0 ]; then
  log "== x86-64 harness BLOCKED: $BLOCKED_COUNT required tool(s) missing =="
  exit 1
fi

# --- X64-01: Assembler availability + object emission ------------------------
log "== X64-01 Assembler availability =="
$AS --version >/dev/null 2>&1
as_ver_rc=$?
if [ "$as_ver_rc" -ne 0 ]; then
  blocked_if "X64-01" "x64-base.s" "$AS --version" "as --version failed (rc=$as_ver_rc)"
else
  $AS -o x64-base.o x64-base.s
  as_rc=$?
  if [ -f x64-base.o ]; then obj_exists=yes; else obj_exists=no; fi
  obj_check_rc=0
  [ "$as_rc" -eq 0 ] && [ "$obj_exists" = "yes" ] || obj_check_rc=1
  pass_if "X64-01" "x64-base.s" "$AS -o x64-base.o x64-base.s" "$obj_check_rc" "0" "exit=$as_rc object=$obj_exists"
fi

# --- X64-02: Object format (ELF64 / x86-64 / REL) ---------------------------
log "== X64-02 Object format =="
obj_hdr=$($READELF -h x64-base.o 2>/dev/null) || obj_hdr=""
elf_line=$(printf '%s\n' "$obj_hdr" | grep -E '^  Class:' | head -1 | sed 's/^[^:]*:[[:space:]]*//')
data_line=$(printf '%s\n' "$obj_hdr" | grep -E '^  Data:' | head -1 | sed 's/^[^:]*:[[:space:]]*//')
mach_line=$(printf '%s\n' "$obj_hdr" | grep -E '^  Machine:' | head -1 | sed 's/^[^:]*:[[:space:]]*//')
type_line=$(printf '%s\n' "$obj_hdr" | grep -E '^  Type:' | head -1 | sed 's/^[^:]*:[[:space:]]*//')
rc=0
case "$elf_line" in *ELF64*) ;; *) rc=1;; esac
case "$data_line" in *little*endian*) ;; *) rc=1;; esac
case "$mach_line" in *X86-64*) ;; *) rc=1;; esac
case "$type_line" in *REL*) ;; *) rc=1;; esac
[ -n "$elf_line" ] && [ -n "$data_line" ] && [ -n "$mach_line" ] && [ -n "$type_line" ] || rc=1
pass_if "X64-02" "x64-base.o" "readelf -h x64-base.o" "$rc" "0" "Class:${elf_line:-<missing>} Data:${data_line:-<missing>} Machine:${mach_line:-<missing>} Type:${type_line:-<missing>}"

# --- X64-03: Linker (static non-PIE, no libc) --------------------------------
log "== X64-03 Linker (static non-PIE, no libc) =="
$LD -o x64-base x64-base.o
ld_rc=$?
exe_check_rc=0
[ "$ld_rc" -eq 0 ] && [ -f x64-base ] || exe_check_rc=1
pass_if "X64-03" "x64-base.o" "$LD -o x64-base x64-base.o" "$exe_check_rc" "0" "exit=$ld_rc executable=$([ -f x64-base ] && echo yes || echo no)"

# --- X64-04: Strict executable ELF contract ----------------------------------
log "== X64-04 Strict executable ELF contract =="
validate_executable x64-base x86-64 > "$WORK/x64-validate.detail" 2>&1
x64_val_rc=$?
x64_val_detail=$(cat "$WORK/x64-validate.detail")
pass_if "X64-04" "x64-base" "validate_executable x64-base x86-64" "$x64_val_rc" "0" "$x64_val_detail"

# --- X64-05: Native execution (exit 42) --------------------------------------
log "== X64-05 Native execution (exit 42) =="
./x64-base; rc=$?
pass_if "X64-05" "x64-base" "./x64-base" "$rc" "42" "exit=$rc"

# --- X64-06: ABI probes -------------------------------------------------------
run_abi() {
  local name="$1" src="$2" expect_exit="$3"
  log "== X64-06 ABI probe: $name =="
  $AS -o "${name}.o" "$src" 2>/dev/null
  as_rc=$?
  if [ "$as_rc" -ne 0 ]; then
    report "X64-06-$name" "$src" "as" "$as_rc" "$expect_exit" "assembler failed (rc=$as_rc)" "FAIL"
    return
  fi
  $LD -o "${name}" "${name}.o" 2>/dev/null
  ld_rc=$?
  if [ "$ld_rc" -ne 0 ]; then
    report "X64-06-$name" "$src" "ld" "$ld_rc" "$expect_exit" "linker failed (rc=$ld_rc)" "FAIL"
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

# --- X64-07: Stack argument location (disassembly verification) --------------
log "== X64-07 Stack argument location (disassembly) =="
$AS -o x64-stack.o x64-stack.s
as_rc=$?
if [ "$as_rc" -ne 0 ]; then
  report "X64-07" "x64-stack.s" "as -o x64-stack.o x64-stack.s" "$as_rc" "0" "assembler failed (rc=$as_rc)" "FAIL"
else
  $OBJDUMP -d -M intel x64-stack.o > x64-stack.dis 2>/dev/null
  od_rc=$?
  stack_ref="no"
  if [ "$od_rc" -eq 0 ] && grep -Eq '\[rsp\+0x8\]' x64-stack.dis; then
    stack_ref="yes"
  fi
  stack_check_rc=0
  [ "$od_rc" -eq 0 ] && [ "$stack_ref" = "yes" ] || stack_check_rc=1
  pass_if "X64-07" "x64-stack.s" "objdump -d -M intel x64-stack.o | grep \\[rsp+0x8\\]" "$stack_check_rc" "0" "objdump_rc=$od_rc stack_ref=$stack_ref"
fi

TOTAL=$((FAIL_COUNT + BLOCKED_COUNT))
log "== x86-64 harness complete: $PASS_COUNT passed, $FAIL_COUNT failure(s), $BLOCKED_COUNT blocked =="
if [ "$TOTAL" -gt 0 ]; then
  exit 1
else
  exit 0
fi
