#!/usr/bin/env bash
# Hydrolang M0 negative / adversarial validation.
#
# This suite proves the harness detects failures end-to-end by invoking the
# REAL production M0 harness scripts (run_x86_64.sh, run_aarch64.sh,
# run_reloc.sh, run_all.sh) with faults injected through isolated temporary
# workspaces, PATH-restricted tool directories, and controlled malformed
# fixtures. It does NOT reimplement the harness's PASS/FAIL logic.
#
# Design:
#   * One parent temporary directory per test run; everything lives under it.
#   * A single cleanup trap removes the parent dir on EXIT, INT and TERM.
#   * No trap overwriting; no source fixture is ever modified.
#   * No persistent artifacts remain in the repository.
#   * Repeated runs produce deterministic outcomes.
#   * Result semantics: PASS = behavior valid, FAIL = validation requirement
#     violated, BLOCKED = prerequisite unavailable. A missing prerequisite
#     never becomes PASS; a malformed artifact never becomes BLOCKED when the
#     validation tools are available.
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"

NEG_X64="$REPO_ROOT/tests/m0/scripts/run_x86_64.sh"
NEG_ARM64="$REPO_ROOT/tests/m0/scripts/run_aarch64.sh"
NEG_RELOC="$REPO_ROOT/tests/m0/scripts/run_reloc.sh"
NEG_ALL="$REPO_ROOT/tests/m0/scripts/run_all.sh"

# --- Parent temp dir + single cleanup strategy --------------------------------
NEG_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/hydrolang-m0-negative.XXXXXXXX" 2>/dev/null)"
if [ -z "$NEG_ROOT" ] || [ ! -d "$NEG_ROOT" ]; then
  printf 'BLOCKED: cannot create temporary output directory\n' >&2
  exit 1
fi
cleanup() { rm -rf "$NEG_ROOT" 2>/dev/null; }
trap 'cleanup' EXIT
trap 'cleanup; exit 130' INT
trap 'cleanup; exit 143' TERM

WS="$NEG_ROOT/ws"
mkdir -p "$WS"

NEG_PASS=0
NEG_FAIL=0
NEG_BLOCKED=0

neg_record() {
  # neg_record <scenario> <expected> <actual> <detail>
  local scenario="$1" expected="$2" actual="$3" detail="$4"
  local result
  if [ "$actual" = "$expected" ]; then
    result="PASS"; NEG_PASS=$((NEG_PASS + 1))
  else
    result="FAIL"; NEG_FAIL=$((NEG_FAIL + 1))
  fi
  printf '%-10s %-34s expected=%-9s actual=%-9s %s\n' "$result" "$scenario" "$expected" "$actual" "$detail"
}

# judge <exit_code> <output> -> PASS | FAIL | BLOCKED
judge() {
  local rc="$1" out="$2"
  if [ "$rc" -eq 0 ]; then
    # Exit 0 but output indicates failure -> inconsistent, report FAIL
    if printf '%s\n' "$out" | grep -Eq 'FAIL:|Result       : FAIL'; then
      echo "FAIL"; return
    fi
    echo "PASS"; return
  fi
  if printf '%s\n' "$out" | grep -Eq 'BLOCKED'; then
    echo "BLOCKED"; return
  fi
  echo "FAIL"
}

# --- Controlled malformed x86-64 executable fixtures --------------------------
# Built once, never written into the source tree.
cd "$WS" || exit 1
cp "$REPO_ROOT/tests/m0/x86_64/x64-base.s" .
as -o x64-base.o x64-base.s && ld -o x64-base x64-base.o
valid_exe="$WS/x64-base"

make_bad() {
  # make_bad <name> <hex byte> <seek offset> [count]
  local name="$1" byte="$2" seek="$3" count="${4:-1}"
  cp "$valid_exe" "$name"
  printf "\\x$byte" | dd of="$name" bs=1 seek="$seek" count="$count" conv=notrunc 2>/dev/null
}

make_bad badclass 01 4      # EI_CLASS = ELF32
make_bad badendian 02 5     # EI_DATA = big endian
make_bad badmachine b7 18   # e_machine = AArch64 (wrong for x86-64)
make_bad badtype 01 16      # e_type = REL (wrong for executable)
# e_entry = 0x00402000 (not _start, not inside an executable LOAD segment)
printf '\x00\x20\x40\x00\x00\x00\x00\x00' | dd of=badentry bs=1 seek=24 count=8 conv=notrunc 2>/dev/null
strip --strip-all -o nostart "$valid_exe" 2>/dev/null   # no _start symbol

# Dynamic executable with PT_INTERP + NEEDED libc (unexpected interpreter).
printf '.intel_syntax noprefix\n.text\n.globl _start\n_start:\n    mov edi, 42\n    call exit\n' > dyn.s
as -o dyn.o dyn.s && ld -o dyn dyn.o -lc

# --- Restricted-PATH tool directory (simulates missing prerequisite) ---------
make_tooldir() {
  # make_tooldir <omit_tool> -> prints a dir with symlinks to every external
  # tool the harnesses need except <omit_tool>.
  local omit="$1" dir real t
  dir="$(mktemp -d "$NEG_ROOT/tooldir.XXXXXXXX")"
  for t in bash cp mktemp readelf grep sed head dirname basename rm as ld nm objdump \
           aarch64-linux-gnu-as aarch64-linux-gnu-ld aarch64-linux-gnu-readelf \
           aarch64-linux-gnu-nm aarch64-linux-gnu-objdump qemu-aarch64; do
    [ "$t" = "$omit" ] && continue
    real="$(command -v "$t" 2>/dev/null)" || continue
    [ -n "$real" ] && ln -sf "$real" "$dir/$t"
  done
  printf '%s\n' "$dir"
}

run_with_path() {
  # run_with_path <tooldir> <command...>
  local tooldir="$1"; shift
  local out rc
  out="$(PATH="$tooldir" bash "$@" 2>&1)"; rc=$?
  printf '%s\n' "$out"
  return "$rc"
}

# --- 1-6. Missing prerequisite tools -> BLOCKED -------------------------------
expect_blocked() {
  # expect_blocked <label> <script> <omit_tool>
  local label="$1" script="$2" omit="$3"
  local tooldir out rc actual
  tooldir="$(make_tooldir "$omit")"
  out="$(run_with_path "$tooldir" "$script")"; rc=$?
  actual="$(judge "$rc" "$out")"
  neg_record "$label" "BLOCKED" "$actual" \
    "invoked $script; PATH with $omit removed; rc=$rc"
}

expect_blocked "1. Missing assembler"       "$NEG_X64"   as
expect_blocked "2. Missing linker"          "$NEG_X64"   ld
expect_blocked "3. Missing readelf"         "$NEG_X64"   readelf
expect_blocked "4. Missing objdump"         "$NEG_X64"   objdump
expect_blocked "5. Missing nm"              "$NEG_X64"   nm
expect_blocked "6. Missing cross-arch nm"   "$NEG_ARM64" aarch64-linux-gnu-nm

# --- 7-13. Malformed ELF executables -> FAIL (strict ELF contract) -----------
expect_fail_file() {
  # expect_fail_file <label> <file> [arch]
  local label="$1" file="$2" arch="${3:-x86-64}"
  local out rc actual
  out="$(bash "$NEG_X64" "$file" "$arch" 2>&1)"; rc=$?
  actual="$(judge "$rc" "$out")"
  neg_record "$label" "FAIL" "$actual" \
    "invoked $NEG_X64 $file $arch; rc=$rc"
}

expect_pass_file() {
  # expect_pass_file <label> <file> [arch]
  local label="$1" file="$2" arch="${3:-x86-64}"
  local out rc actual
  out="$(bash "$NEG_X64" "$file" "$arch" 2>&1)"; rc=$?
  actual="$(judge "$rc" "$out")"
  neg_record "$label" "PASS" "$actual" \
    "invoked $NEG_X64 $file $arch; rc=$rc"
}

expect_pass_file "7-ctrl. Valid x86-64 executable (control)" "$valid_exe"
expect_fail_file   "7. Invalid ELF class"        "$WS/badclass"
expect_fail_file   "7b. Wrong byte order"        "$WS/badendian"
expect_fail_file   "8. Wrong ELF architecture"   "$WS/badmachine"
expect_fail_file   "9. Wrong ELF type"           "$WS/badtype"
expect_fail_file   "10. Missing _start"          "$WS/nostart"
expect_fail_file   "11. Entry point mismatch"    "$WS/badentry"
expect_fail_file   "13. Unexpected interpreter"  "$WS/dyn" x86-64

# 12. Missing required executable section (.text): strip the .text section
#     from a copy of the valid executable; the executable contract requires
#     the .text-backed loadable segment, so this must be rejected.
objcopy -R .text "$valid_exe" "$WS/notext" 2>/dev/null
expect_fail_file "12. Missing required section" "$WS/notext" x86-64

# --- 14-17. Relocation validation via the real relocation harness -------------
# 14. Invalid relocation type: a fixture whose global-call relocation is not
#     R_X86_64_PLT32 (a data-reference R_X86_64_32S instead).
printf '.intel_syntax noprefix\n.section .rodata\n.align 8\nx: .quad 42\n.text\n.globl _start\n_start:\n    lea rax, [x]\n    mov eax, 60\n    mov edi, eax\n    syscall\n' > "$WS/x64-reloc-global.s"
M0_X64_FIXTURE_DIR="$WS" out="$(M0_X64_FIXTURE_DIR="$WS" bash "$NEG_RELOC" 2>&1)"; rc=$?
actual="$(judge "$rc" "$out")"
neg_record "14. Invalid relocation type" "FAIL" "$actual" \
  "invoked $NEG_RELOC with M0_X64_FIXTURE_DIR=$WS (x64-reloc-global.s -> R_X86_64_32S); rc=$rc"

# 15. Missing relocation record: x64-reloc-global.s replaced by a fixture with no
#     relocations, so the expected R_X86_64_PLT32 record is absent.
cp "$REPO_ROOT/tests/m0/x86_64/x64-base.s" "$WS/x64-reloc-global.s"
M0_X64_FIXTURE_DIR="$WS" out="$(M0_X64_FIXTURE_DIR="$WS" bash "$NEG_RELOC" 2>&1)"; rc=$?
actual="$(judge "$rc" "$out")"
neg_record "15. Missing relocation record" "FAIL" "$actual" \
  "invoked $NEG_RELOC with M0_X64_FIXTURE_DIR=$WS (x64-reloc-global.s has no relocation); rc=$rc"

# 16. Undefined symbol rejected: default fixtures; the harness requires the
#     linker to fail and the diagnostic to name the undefined symbol.
out="$(bash "$NEG_RELOC" 2>&1)"; rc=$?
actual="$(judge "$rc" "$out")"
neg_record "16. Undefined symbol rejected" "PASS" "$actual" \
  "invoked $NEG_RELOC (default fixtures); undefined-symbol sub-test requires as-ok + U missing_sym + ld-fails + diag names symbol; rc=$rc"

# 17. Diagnostic handling validated: the undefined-symbol test only passes when
#     the linker diagnostic names the undefined symbol (enforced, not assumed).
out="$(bash "$NEG_RELOC" 2>&1)"; rc=$?
if [ "$rc" -eq 0 ] && printf '%s\n' "$out" | grep -q 'diag_names_symbol=yes'; then
  actual="PASS"
else
  actual="FAIL"
fi
neg_record "17. Diagnostic handling validated" "PASS" "$actual" \
  "invoked $NEG_RELOC; undefined-symbol diagnostic check enforced; rc=$rc"

# --- 18. Invalid/ unrelated working directory (portability) -> PASS ---------
out="$(cd /tmp && bash "$NEG_X64" 2>&1)"; rc=$?
actual="$(judge "$rc" "$out")"
neg_record "18. Unrelated working directory" "PASS" "$actual" \
  "invoked $NEG_X64 from /tmp; rc=$rc"

# --- 19. Repeated execution after failure -> consistent result ----------------
out1="$(bash "$NEG_X64" "$WS/badclass" x86-64 2>&1)"; rc1=$?
out2="$(bash "$NEG_X64" "$WS/badclass" x86-64 2>&1)"; rc2=$?
a1="$(judge "$rc1" "$out1")"; a2="$(judge "$rc2" "$out2")"
if [ "$a1" = "FAIL" ] && [ "$a2" = "FAIL" ] && [ "$rc1" = "$rc2" ]; then
  actual="PASS"
else
  actual="FAIL"
fi
neg_record "19. Repeated execution after failure" "PASS" "$actual" \
  "badclass run1 rc=$rc1 ($a1) run2 rc=$rc2 ($a2)"

# --- 20. Clean execution after fault injection removed -> PASS ----------------
out="$(bash "$NEG_ALL" 2>&1)"; rc=$?
actual="$(judge "$rc" "$out")"
neg_record "20. Clean execution after fault removed" "PASS" "$actual" \
  "invoked $NEG_ALL (no fault); rc=$rc"

# --- 21. Missing executable -> FAIL ------------------------------------------
out="$(bash "$NEG_X64" /nonexistent/path/to/executable x86-64 2>&1)"; rc=$?
actual="$(judge "$rc" "$out")"
neg_record "21. Missing executable" "FAIL" "$actual" \
  "invoked $NEG_X64 /nonexistent/path/to/executable x86-64; rc=$rc"

# --- 22. Missing program headers (e_phnum=0) -> FAIL -------------------------
# Build a minimal ELF64 EXEC header with no program headers (e_phnum=0),
# nonzero entry point, correct class/data/machine/type. validate_executable
# must reject it because there are no LOAD segments.
printf '\x7fELF\x02\x01\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02\x00\x3e\x00\x01\x00\x00\x00\x78\x10\x40\x00\x00\x00\x00\x00\x00\x00\x00\x00\x40\x00\x00\x00\x00\x00\x00\x00' > "$WS/no_phdr"
chmod +x "$WS/no_phdr"
out="$(bash "$NEG_X64" "$WS/no_phdr" x86-64 2>&1)"; rc=$?
actual="$(judge "$rc" "$out")"
neg_record "22. Missing program headers" "FAIL" "$actual" \
  "invoked $NEG_X64 $WS/no_phdr x86-64; rc=$rc"

# --- 23. Diagnostic fault injection -> FAIL ----------------------------------
# Inject a linker whose diagnostic does NOT contain the expected undefined
# symbol. The harness's undefined-symbol sub-test (RELOC-*-05) requires the
# diagnostic to name the symbol; a wrong diagnostic must be rejected.
# Build a wrapper that calls the real ld but replaces the diagnostic.
mkdir -p "$WS/fakeld"
cat > "$WS/fakeld/ld" << 'WRAPPER'
#!/bin/bash
# Wrapper around ld that emits a diagnostic NOT naming the expected symbol.
real_ld="$(command -v ld.real 2>/dev/null || command -v ld)"
# Run the real linker, suppress its stderr so only our diagnostic is seen.
"$real_ld" "$@" 2>/dev/null
real_rc=$?
# Override stderr with a wrong diagnostic (does not name missing_sym)
echo "ld: error: undefined reference to some_other_symbol" >&2
exit $real_rc
WRAPPER
chmod +x "$WS/fakeld/ld"
# Also provide ld.real as the actual ld for the wrapper to call
cp "$(command -v ld)" "$WS/fakeld/ld.real"

# Run the relocation harness with the fakeld directory first on PATH
out="$(PATH="$WS/fakeld:$PATH" bash "$NEG_RELOC" 2>&1)"; rc=$?
actual="$(judge "$rc" "$out")"
neg_record "23. Diagnostic fault injection" "FAIL" "$actual" \
  "invoked $NEG_RELOC with fakeld on PATH; wrong diagnostic (names some_other_symbol, not missing_sym); rc=$rc"

# --- 24. Framework self-test: unexpected nonzero exit detected ---------------
# Verify the judge() function correctly detects an unexpected nonzero exit.
fake_rc=1
fake_out="PASS: everything looks fine"
fake_actual="$(judge "$fake_rc" "$fake_out")"
if [ "$fake_actual" = "FAIL" ]; then
  self_test_result="PASS"
else
  self_test_result="FAIL"
fi
neg_record "24. Framework self-test: nonzero exit detected" "PASS" "$self_test_result" \
  "judge(rc=1, out='PASS: everything looks fine') -> $fake_actual"

# --- 25. Framework self-test: unexpected zero exit detected ------------------
# Verify the judge() function correctly detects an unexpected zero exit when
# the harness reports failure.
fake_rc=0
fake_out="FAIL: something went wrong"
fake_actual="$(judge "$fake_rc" "$fake_out")"
if [ "$fake_actual" = "FAIL" ]; then
  self_test_result="PASS"
else
  self_test_result="FAIL"
fi
neg_record "25. Framework self-test: zero exit with FAIL output detected" "PASS" "$self_test_result" \
  "judge(rc=0, out='FAIL: something went wrong') -> $fake_actual"

# --- 26. Framework self-test: missing prerequisite detected ------------------
# Verify that a missing prerequisite produces BLOCKED, not PASS.
fake_rc=1
fake_out="BLOCKED: required tool 'ld' not found on PATH"
fake_actual="$(judge "$fake_rc" "$fake_out")"
if [ "$fake_actual" = "BLOCKED" ]; then
  self_test_result="PASS"
else
  self_test_result="FAIL"
fi
neg_record "26. Framework self-test: missing prerequisite -> BLOCKED" "PASS" "$self_test_result" \
  "judge(rc=1, out='BLOCKED: required tool ld not found') -> $fake_actual"

echo ""
TOTAL=$((NEG_PASS + NEG_FAIL + NEG_BLOCKED))
printf '== Negative/adversarial validation complete: %d passed, %d failed, %d blocked ==\n' "$NEG_PASS" "$NEG_FAIL" "$NEG_BLOCKED"
if [ "$NEG_FAIL" -gt 0 ]; then
  exit 1
fi
exit 0
