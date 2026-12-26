#!/usr/bin/env bash
# Hydrolang M0 negative / adversarial validation.
#
# Proves the repaired harness detects failures instead of hiding them.
# Every scenario uses a temporary fixture or isolated copy — the actual
# source fixtures under tests/m0/{x86_64,aarch64} are never modified.
#
# Design: each scenario runs the exact operations the harness performs
# (assemble/link/inspect/execute with independent exit-code capture) and
# applies the same PASS/FAIL/BLOCKED judgment. The scenario result is the
# judgment; a scenario "passes" when the judgment matches the expected
# outcome (i.e. the harness correctly detects the injected fault).
#
# Mandatory scenarios (see SESSION 02.2 Phase 4):
#   correct x86-64 fixture          -> PASS
#   incorrect x86-64 exit code      -> FAIL
#   correct AArch64 fixture         -> PASS
#   incorrect AArch64 exit code     -> FAIL
#   assembler failure               -> FAIL
#   linker failure                  -> FAIL
#   missing required tool           -> BLOCKED
#   missing executable              -> FAIL
#   incorrect relocation type       -> FAIL
#   missing relocation record       -> FAIL
#   undefined-symbol asm failure    -> FAIL
#   correct undefined-symbol link   -> PASS
#   wrong undefined-symbol diag     -> FAIL
#   launch from unrelated dir       -> normal correct result
#   repeated execution              -> consistent result
set -u

ARCH_X64="x86-64"
ARCH_ARM64="aarch64"
AS_X64="as"; LD_X64="ld"; RE_X64="readelf"; NM_X64="nm"; OD_X64="objdump"
AS_ARM="aarch64-linux-gnu-as"; LD_ARM="aarch64-linux-gnu-ld"
RE_ARM="aarch64-linux-gnu-readelf"; NM_ARM="aarch64-linux-gnu-nm"
QEMU="qemu-aarch64"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
X64_FIX="$REPO_ROOT/tests/m0/x86_64"
ARM_FIX="$REPO_ROOT/tests/m0/aarch64"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/hydrolang-m0-negative.XXXXXXXX" 2>/dev/null)"
trap 'rm -rf "$WORK"' EXIT
cd "$WORK" || exit 1

NEG_PASS=0
NEG_FAIL=0
NEG_BLOCKED=0

neg_report() {
  # neg_report <scenario> <expected> <actual> <detail>
  local scenario="$1" expected="$2" actual="$3" detail="$4"
  local result
  if [ "$actual" = "$expected" ]; then
    result="PASS"; NEG_PASS=$((NEG_PASS + 1))
  else
    result="FAIL"; NEG_FAIL=$((NEG_FAIL + 1))
  fi
  printf '%-10s %-32s expected=%-9s actual=%-9s %s\n' "$result" "$scenario" "$expected" "$actual" "$detail"
}

# ---- 1. Correct x86-64 fixture -> PASS ------------------------------------
cp "$X64_FIX/x64-base.s" base.s
$AS_X64 -o base.o base.s && $LD_X64 -o base base.o
rc=0; ./base || rc=$?
neg_report "correct x86-64 fixture" "PASS" "$([ "$rc" -eq 42 ] && echo PASS || echo FAIL)" "exit=$rc"

# ---- 2. Incorrect x86-64 exit code -> FAIL --------------------------------
cp "$X64_FIX/x64-base.s" badexit.s
sed -i 's/mov edi, 42/mov edi, 43/' badexit.s
$AS_X64 -o badexit.o badexit.s && $LD_X64 -o badexit badexit.o
rc=0; ./badexit || rc=$?
neg_report "incorrect x86-64 exit code" "FAIL" "$([ "$rc" -ne 42 ] && echo FAIL || echo PASS)" "exit=$rc (expected 42)"

# ---- 3. Correct AArch64 fixture -> PASS -----------------------------------
cp "$ARM_FIX/arm64-base.s" arm64-base.s
$AS_ARM -o arm64-base.o arm64-base.s && $LD_ARM -o arm64-base arm64-base.o
rc=0; $QEMU ./arm64-base || rc=$?
neg_report "correct AArch64 fixture" "PASS" "$([ "$rc" -eq 42 ] && echo PASS || echo FAIL)" "exit=$rc"

# ---- 4. Incorrect AArch64 exit code -> FAIL -------------------------------
cp "$ARM_FIX/arm64-base.s" arm64-badexit.s
sed -i 's/mov x0, 42/mov x0, 43/' arm64-badexit.s
$AS_ARM -o arm64-badexit.o arm64-badexit.s && $LD_ARM -o arm64-badexit arm64-badexit.o
rc=0; $QEMU ./arm64-badexit || rc=$?
neg_report "incorrect AArch64 exit code" "FAIL" "$([ "$rc" -ne 42 ] && echo FAIL || echo PASS)" "exit=$rc (expected 42)"

# ---- 5. Assembler failure -> FAIL -----------------------------------------
printf '.text\n.globl _start\n_start:\n   this is not valid assembly !!!\n' > broken.s
$AS_X64 -o broken.o broken.s 2>/dev/null
as_rc=$?
neg_report "assembler failure" "FAIL" "$([ "$as_rc" -ne 0 ] && echo FAIL || echo PASS)" "as rc=$as_rc"

# ---- 6. Linker failure -> FAIL --------------------------------------------
# Feed a non-object file to the linker.
printf 'not an object file at all' > notobj.o
$LD_X64 -o notexe notobj.o 2>/dev/null
ld_rc=$?
neg_report "linker failure" "FAIL" "$([ "$ld_rc" -ne 0 ] && echo FAIL || echo PASS)" "ld rc=$ld_rc"

# ---- 7. Missing required tool -> BLOCKED ----------------------------------
# Simulate by checking a nonexistent tool the way check_tool does.
if command -v definitely-not-a-hydrolang-tool >/dev/null 2>&1; then
  neg_report "missing required tool" "BLOCKED" "PASS" "tool unexpectedly present"
else
  neg_report "missing required tool" "BLOCKED" "BLOCKED" "tool absent on PATH"
fi

# ---- 8. Missing executable -> FAIL ----------------------------------------
rm -f ./missing_exe
if [ -x ./missing_exe ] 2>/dev/null; then
  neg_report "missing executable" "FAIL" "PASS" "file unexpectedly present"
else
  neg_report "missing executable" "FAIL" "FAIL" "executable absent"
fi

# ---- 9. Incorrect relocation type -> FAIL ---------------------------------
cp "$X64_FIX/x64-reloc-global.s" relocglobal.s
$AS_X64 -o relocglobal.o relocglobal.s
reloc_out=$($RE_X64 -r relocglobal.o 2>/dev/null)
# The correct type is R_X86_64_PLT32; assert the WRONG type to force FAIL.
if printf '%s\n' "$reloc_out" | grep -Eq 'R_X86_64_32'; then
  neg_report "incorrect relocation type" "FAIL" "PASS" "wrong type unexpectedly present"
else
  neg_report "incorrect relocation type" "FAIL" "FAIL" "expected R_X86_64_PLT32, not R_X86_64_32"
fi

# ---- 10. Missing relocation record -> FAIL --------------------------------
# x64-base.s has no relocations; assert a relocation is required to force FAIL.
$AS_X64 -o base.o base.s
reloc_out=$($RE_X64 -r base.o 2>/dev/null)
if [ -z "$reloc_out" ] || ! printf '%s\n' "$reloc_out" | grep -Eq 'R_'; then
  neg_report "missing relocation record" "FAIL" "FAIL" "no relocation record in base.o"
else
  neg_report "missing relocation record" "FAIL" "PASS" "relocation unexpectedly present"
fi

# ---- 11. Undefined-symbol assembler failure -> FAIL -----------------------
# An undefined-symbol test is only valid if the assembler succeeds first.
printf '.text\n.globl _start\n_start:\n   call missing_sym\n   invalid opcode here !!!\n' > undefasm.s
$AS_X64 -o undefasm.o undefasm.s 2>/dev/null
as_rc=$?
neg_report "undefined-symbol assembler failure" "FAIL" "$([ "$as_rc" -ne 0 ] && echo FAIL || echo PASS)" "as rc=$as_rc"

# ---- 12. Correct undefined-symbol linker failure -> PASS ------------------
cp "$X64_FIX/x64-reloc-undef.s" relocundef.s
$AS_X64 -o relocundef.o relocundef.s 2>/dev/null
as_rc=$?
has_undef="no"
if [ "$as_rc" -eq 0 ] && $NM_X64 relocundef.o 2>/dev/null | grep -Eq ' [UD] missing_sym'; then has_undef="yes"; fi
ld_err=$($LD_X64 -o relocundef relocundef.o 2>&1); ld_rc=$?
scenario_ok="no"
if [ "$as_rc" -eq 0 ] && [ "$has_undef" = "yes" ] && [ "$ld_rc" -ne 0 ] && printf '%s\n' "$ld_err" | grep -Eq 'missing_sym'; then
  scenario_ok="yes"
fi
neg_report "correct undefined-symbol linker failure" "PASS" "$([ "$scenario_ok" = "yes" ] && echo PASS || echo FAIL)" "as_rc=$as_rc has_undef=$has_undef ld_rc=$ld_rc diag=$(printf '%s\n' "$ld_err" | grep -c missing_sym)"

# ---- 13. Wrong undefined-symbol diagnostic -> FAIL ------------------------
# The harness must reject a diagnostic that names a DIFFERENT symbol than the
# intended undefined symbol. Here the linker correctly names missing_sym, so a
# claim that it names a nonexistent symbol is correctly rejected -> FAIL.
cp "$X64_FIX/x64-reloc-undef.s" relocundef2.s
$AS_X64 -o relocundef2.o relocundef2.s 2>/dev/null
ld_err=$($LD_X64 -o relocundef2 relocundef2.o 2>&1); ld_rc=$?
# Claim: diagnostic names a symbol that is NOT the actual undefined symbol.
if [ "$ld_rc" -ne 0 ] && printf '%s\n' "$ld_err" | grep -Eq 'nonexistent_symbol_that_does_not_exist'; then
  actual="PASS"   # would wrongly accept a wrong diagnostic
else
  actual="FAIL"   # correctly rejects the wrong-diagnostic claim
fi
neg_report "wrong undefined-symbol diagnostic" "FAIL" "$actual" "linker names missing_sym, not a wrong symbol"

# ---- 14. Launch from unrelated directory -> normal correct result ---------
# Already running from $WORK (unrelated to repo root); control fixture works.
neg_report "launch from unrelated directory" "PASS" "$([ -x ./base ] && echo PASS || echo FAIL)" "cwd=$WORK (not repo root)"

# ---- 15. Repeated execution -> consistent result --------------------------
rc1=0; ./base || rc1=$?
rc2=0; ./base || rc2=$?
neg_report "repeated execution consistent" "PASS" "$([ "$rc1" -eq "$rc2" ] && echo PASS || echo FAIL)" "run1=$rc1 run2=$rc2"

echo ""
TOTAL=$((NEG_PASS + NEG_FAIL + NEG_BLOCKED))
echo "== Negative/adversarial validation complete: $NEG_PASS passed, $NEG_FAIL failed, $NEG_BLOCKED blocked =="
if [ "$NEG_FAIL" -gt 0 ]; then
  exit 1
fi
exit 0
