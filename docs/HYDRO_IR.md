# Hydrolang — Hydro IR Specification (v0.1.0 — revised Session 01.2)

- **Purpose:** the architecture-independent boundary between frontend and
  backends — small enough to implement in Assembly, complete enough for
  every v0.1.0 construct, with verification rules that are actually correct
  for arbitrary control flow.
- **Status:** SPECIFIED (HYD-DEC-013 as amended by HYD-DEC-017). Not
  implemented; the textual dump is the golden-test surface from M4 onward.
- **Verification:** IR validation fixtures (§7, M4); backend parity (M5/M6).

## 1. Design principles

Non-SSA, three-address, virtual registers, basic blocks with explicit
terminators (ADR-003). No physical registers, no syscall numbers, no
`idiv`/trap semantics, no target types. Integer widths and float kinds only.
Source-level overflow/division semantics (`TYPE_SYSTEM.md` §4) are carried
by opcode choice (signed vs unsigned variants), never by target quirks.
The IR contains **no** fall-through: the next block in list order is never
an implicit successor (§4.1).

## 2. Types and static data model

Every value has a `type_id` into the module type table (`TypeDesc`,
`DATA_LAYOUT.md` §7.5):

```text
type_id 0     : NONE (invalid/unset; verifier rejects in any used position)
type_id 1..15 : primitive, fixed order:
  1 VOID 2 BOOL 3 CHAR 4 I8 5 I16 6 I32 7 I64 8 U8 9 U16 10 U32 11 U64
  12 F32 13 F64 14 USIZE 15 ISIZE
type_id 16..  : interned compounds: PTR(elem_type_id) | STRUCT(struct_id)
                | ARRAY(elem_type_id, len)
```

Struct table entries are `StructDesc` records (`DATA_LAYOUT.md` §7.6):
name, field array `(name_id, type_id, offset, size, align)`, size, align —
offsets computed once by semantic/layout (`TYPE_SYSTEM.md` §3.3) and shared
verbatim by both backends. Pointer size is 8 on both targets (LP64).

**Static data** (`StaticDesc`, §3): string literals (decoded bytes, known
length) and module constants (compile-time-evaluated values) are module
statics referenced from IR only by index (`STATIC_ADDR`, §4.2). Backends
assign section offsets; the IR stores no offsets and no section names.

## 3. Memory layouts (normative; calculations in `DATA_LAYOUT.md` §7.7)

All structures are 8-byte aligned (alignment 8 except nested `SourceLoc`,
alignment 4). `-1` in an `i32` register field means "absent" (§4).

```text
Instr (32 bytes, align 8):
  +0  op            u32   opcode (§4.2); 0 = invalid
  +4  result_type   u32   type_id of dst value; VOID(1) for value-less ops
  +8  dst           i32   destination vreg, or -1
  +12 src1          i32   first operand vreg / callee fn index / count vreg, or -1
  +16 src2          i32   second operand vreg / arg count (CALL), or -1
  +20 reserved      u32   must be 0
  +24 imm           i64   per-opcode immediate (§4.2): constant bits or
                          byte offset or CallArgs pointer (as integer bits)

BasicBlock (64 bytes, align 8):
  +0  id               i32   unique within function, >= 0; entry block id is 0
  +4  reserved         u32   0
  +8  instrs           *Instr array (non-terminator instructions only)
  +16 instr_count      u32
  +20 instr_cap        u32
  +24 terminator_kind  u32   1=BR 2=COND_BR 3=RET ; 0 = missing (invalid)
  +28 term_target      i32   block id (BR target / COND_BR true target)
  +32 term_target2     i32   block id (COND_BR false target); -1 otherwise
  +36 term_value       i32   COND_BR: bool vreg. RET: value vreg or -1 (void).
                             BR: -1.
  +40 reserved2        8 bytes, zero
  +48 next_block       *BasicBlock (list order = creation order; NOT a CFG edge)
  +56 reserved3        8 bytes, zero (keeps 64-byte size proven in DATA_LAYOUT)

IRFunction (64 bytes, align 8):
  +0  name        *u8   owned plain (unmangled) function name, NUL-terminated
  +8  name_len    u64   length excluding NUL
  +16 module_id   u32   defining module (driver load order)
  +20 param_count u32
  +24 params      *ParamRec array of param_count records {vreg i32, type_id u32} (8 B each)
  +32 return_type u32   type_id
  +36 flags       u32   bit0 = external/builtin (no blocks; §4.4)
  +40 first_block *BasicBlock (null iff external)
  +48 loc         SourceLoc (16 B)

IRModule (64 bytes, align 8):
  +0  functions      *IRFunction array (contiguous, emission order) — index = fn index
  +8  function_count u64
  +16 types          *TypeDesc array (shared with semantic table)
  +24 type_count     u64
  +32 structs        *StructDesc array
  +40 struct_count   u64
  +48 statics        *StaticDesc linked list (via StaticDesc.next)
  +56 static_count   u64

StaticDesc (48 bytes, align 8):
  +0  name *u8 (owned; may be null for anonymous string literals)
  +8  type_id u32 (STRING: ARRAY(U8,N) type id; CONST: value type id)
  +12 kind u32 (1=STRING 2=CONST_DATA)
  +16 size u64 (byte size of data)
  +24 align u64 (alignment of data: STRING 1; CONST alignof(type))
  +32 data *u8 (owned bytes; STRING: decoded bytes; CONST: value bytes LE)
  +40 next *StaticDesc

CallArgs (16 bytes, align 8):
  +0 count u32    +4 reserved u32=0    +8 args *i32 array (vreg ids, count entries)
```

VReg numbering: params are vregs `0..param_count-1` (their types from
`params[]`); temporaries are allocated in increasing order per function by
the emitter. Each vreg index has **one static type for the whole function**
(§5 rule 2): assigned by its parameter record or by its defining
instruction's `result_type`; every later definition must agree.

## 4. Control-flow graph and instruction schemas

### 4.1 Blocks and terminators

- A function is a list of basic blocks. The **entry block** is
  `first_block` (id 0). Every block has **exactly one terminator**, stored
  once — in `BasicBlock.terminator_kind` — never also as an `Instr`. The
  `instrs` array contains only non-terminator instructions, so "no
  instruction after a terminator" holds by construction.
- Successors come **only** from terminators: `BR → {term_target}`,
  `COND_BR → {term_target, term_target2}`, `RET → {}`. List order
  (`next_block`) carries no control meaning. The emitter must emit an
  explicit `BR` to the next block whenever execution would fall through.
- A block with `terminator_kind = 0`, a target id naming no block in the
  same function, or `term_target = -1` on BR/COND_BR is invalid (§5).
- Unreachable blocks are legal IR (e.g. after `ret`): they must still
  satisfy the structural rules of §5 (rules 1, 3–6) and their operands must
  name vregs defined *somewhere* in the function, but definite-assignment
  path conditions (rule 2) do not apply to them (§5.1). `RET` need not be
  reachable (an infinite loop is legal IR).
- Block ids are unique per function; the verifier rejects duplicates.
  Dump labels are derived: `L<fn_index>_<block_id>`-style numbering is an
  emitter detail frozen by goldens; ids themselves are normative.

### 4.2 Opcode table (normative)

`dst`/`src1`/`src2` are vreg ids unless stated. "type(v)" is the vreg's
static type (§3). Result type field must equal the stated type.
**Operand type classes (verifier-enforced):** "integer" below means
`{I8,I16,I32,I64,U8,U16,U32,U64,USIZE,ISIZE}` plus `CHAR` for
`ADD/SUB/MUL/SDIV/UDIV/SMOD/UMOD/NEG` and `ULT/ULE/UGT/UGE` only (`CHAR`
is an unsigned byte range, `TYPE_SYSTEM.md` §2); `BOOL`, floats, and
pointers are never arithmetic operands. Signed comparisons
(`SLT`…`SGE`, `SDIV`/`SMOD`) require signed integer operand types
(`CHAR` excluded); unsigned comparisons/div/mod require unsigned
integer types or `CHAR`. `CONST` with `result_type = BOOL` must have
`imm ∈ {0,1}`. All loads/
stores are naturally aligned: alignment is `alignof(pointee)` by
construction — no alignment field exists, and a misaligned typed access is
impossible in valid IR (pointer arithmetic that could misalign is UB at
source level, `MEMORY_MODEL.md` §2).

| Opcode (value) | Operands | Result type | Semantics / validation |
|---|---|---|---|
| `CONST` (1) | dst; imm = bits | any scalar/pointer type in `result_type` | `imm` holds integer value (sign-extended from the type width), IEEE bits for floats, 0/1 bool, char byte, or 0 for null pointer. `src1=src2=-1`. |
| `ADD` (2) `SUB` (3) `MUL` (4) | dst, src1, src2 | integer type | two's-complement wrap (source semantics). Operands same type as result. Pointer arithmetic is **not** ADD: scaling is explicit (§4.3). |
| `SDIV` (5) `UDIV` (6) `SMOD` (7) `UMOD` (8) | dst, src1, src2 | integer type | truncating division / C remainder. Divisor zero and `INT_MIN/-1` are source-level UB — the IR carries no check; backends emit their native sequence (`ABI.md` §5 divergence note). |
| `NEG` (9) | dst, src1 | integer type | wrap negation. |
| `FADD` (10) `FSUB` (11) `FMUL` (12) `FDIV` (13) | dst, src1, src2 | `f32`/`f64` | IEEE-754, round-to-nearest-even. |
| `FNEG` (14) | dst, src1 | `f32`/`f64` | sign-bit flip. |
| `ICMP_EQ` (15) `ICMP_NE` (16) | dst, src1, src2 | `bool` | operands identical type: any integer, `bool`, `char`, float, or pointer. |
| `SLT` (17) `SLE` (18) `SGT` (19) `SGE` (20) | dst, src1, src2 | `bool` | signed integer operands. |
| `ULT` (21) `ULE` (22) `UGT` (23) `UGE` (24) | dst, src1, src2 | `bool` | unsigned integer operands. |
| `PLT` (25) `PLE` (26) `PGT` (27) `PGE` (28) | dst, src1, src2 | `bool` | pointer operands (same-object ordering only — source UB otherwise, `MEMORY_MODEL.md` §2). |
| `FLT` (29) `FLE` (30) `FGT` (31) `FGE` (32) | dst, src1, src2 | `bool` | float operands; NaN behavior per IEEE. |
| `AND` (33) `OR` (34) | dst, src1, src2 | `bool` | operands `bool`. (Emitter lowers `&&`/`||` to branches; AND/OR exist for internal/optimizer use.) |
| `NOT` (35) | dst, src1 | `bool` | operand `bool`. |
| `LOAD` (40) | dst, src1 = ptr | pointee type | `result_type` = pointee of `type(src1)`; `type(src1)` must be `PTR(result_type)`. Loads `sizeof(result_type)` bytes. |
| `STORE` (41) | src1 = ptr, src2 = value; dst=-1 | `VOID` | `type(src2)` must equal pointee of `type(src1)`. |
| `ALLOCA` (42) | dst; src1 = count vreg or -1 | `PTR(elem)` | §4.3. |
| `STATIC_ADDR` (43) | dst; imm = static index | `PTR(elem)` | `result_type` must be `PTR(elem)` where elem = element/value type of `statics[imm]`; for STRING, elem is `U8` and the pointer addresses byte 0. `src1=src2=-1`, `0 ≤ imm < static_count`. |
| `GEP` (48) | dst, src1 = ptr, src2 = byte-offset vreg or -1 | `PTR(elem)`, same as `type(src1)` | address = `src1 + (src2 if ≥0 else imm)` **bytes**. `type(src2)`, if present, must be `ISIZE`. No scaling inside GEP (emitter multiplies first, §4.3). |
| `CAST` (49) | dst, src1 | any type in table | pair (`type(src1)` → `result_type`) must appear in `TYPE_SYSTEM.md` §5 cast table; verifier enforces the same table. |
| `CALL` (50) | dst or -1; src1 = fn index; src2 = arg count; imm = (i64)`CallArgs*` | callee return type, or VOID with dst=-1 | §4.4. |
| `NOP` | — | — | **does not exist** (opcode 0 invalid; no padding instructions). |

Any opcode value not listed (36–39, 44–47, ≥51) is invalid — the verifier
rejects it (this is the "no target opcodes" rule made concrete: there is no
target range in this numbering).

### 4.3 ALLOCA and GEP lowering discipline

`ALLOCA`: `result_type = PTR(elem_type)`. If `src1 ≥ 0`, element count is
the `USIZE` value of vreg `src1` and `imm` must be 0; if `src1 = -1`,
element count is `imm` (a non-negative constant). Alignment = `alignof(elem)`
(must be ≥1; `elem = VOID` invalid). Result is a stack slot living until the
function returns; there is **no failure return** — stack exhaustion is a
process crash (source UB territory, recorded in `MEMORY_MODEL.md` §2).
Heap allocation is never ALLOCA: it is a `CALL` to the external builtin
`hydro_rt_alloc` (§4.4).
Emitter discipline (normative for lowering; verifier does not check this
discipline beyond the schemas): every `let`/`var`/parameter local gets one
slot — an `ALLOCA` emitted in the entry block — address kept in a
symbol→vreg map; reads are `LOAD`, writes are `STORE`. Parameters are
additionally `STORE`d their incoming vreg in the entry block. Expression
temporaries are fresh vregs (single-definition in emitted code), which is
what makes ordinary lowered code pass §5 rule 2.

Indexing lowers to: `idx_ext = CAST<ISIZE>(idx)` (idx already `USIZE` per
source rules, so this is a bit-preserving cast) → `byte = MUL idx_ext,
sizeof(elem)` (layout constant) → `GEP base, byte` → `LOAD`.
Struct field `s.f` lowers to `GEP &s, offset(f)` (imm form) → `LOAD`.
Pointer arithmetic `p + i` lowers identically with elem = pointee.
`&&`/`||` lower to `COND_BR` blocks (short-circuit is observable).

### 4.4 CALL schema (complete)

- `src1` = callee function **index** into `IRModule.functions[]` (emission
  order). `0 ≤ src1 < function_count`.
- `src2` = argument count `n ≥ 0`. `imm` = pointer bits of a `CallArgs`
  record owned by the IR arena (same lifetime as the module): `count` must
  equal `n`, `args[0..n)` are vreg ids in source order.
- `type(args[i])` must equal parameter type *i* of the callee exactly
  (float/int/pointer/struct type ids; literal typing already resolved by
  semantic analysis). No variadic functions exist in v0.1.0 — a call never
  has "extra" arguments.
- `result_type` = callee `return_type`. If return type is `VOID`, `dst`
  must be `-1`; otherwise `dst ≥ 0` and `type(dst) = result_type`.
  Calling a `void` value as a result is impossible by construction.
- Calling convention, argument register/stack placement, struct-by-value
  hidden-pointer rules: backend territory, `ABI.md` §2. The IR carries no
  registers and no convention.
- **External/builtin functions**: an `IRFunction` with `flags.bit0 = 1`
  has no blocks and a fixed signature the verifier checks calls against:
  `hydro_rt_alloc(usize, usize) -> void*`, `hydro_rt_free(void*) -> void`,
  `hydro_rt_arena_reset() -> void`, `std_io__println(u8*, usize) -> void`
  (`RUNTIME_AND_STDLIB.md` §2/§4). User `main` is an ordinary internal
  function. There are no other calls in the language.

### 4.5 Terminators (in `BasicBlock`, §3)

| Kind | Value | Operand rule | Successors |
|---|---:|---|---|
| `BR` | 1 | `term_value = -1`, `term_target2 = -1` | `term_target` |
| `COND_BR` | 2 | `term_value` = vreg of type `bool`; both targets valid ids (equal targets allowed) | true, false |
| `RET` | 3 | return type VOID ⇒ `term_value = -1`; else vreg of exactly the return type | none |

A function's entry block may itself end in `BR`/`RET` (empty body programs);
there is no implicit return.

## 5. Verifier rules (normative; M4 implements exactly these)

1. **Structure.** Every function has ≥1 block (external functions have 0 and
   are exempt from rules 1–2); entry block exists with id 0; block ids are
   unique in the function; every block's `terminator_kind ∈ {1,2,3}`; every
   BR/COND_BR target names an existing block id in the same function;
   `instrs` contains only opcodes from §4.2 (nonzero, listed).
2. **Vreg typing and definite assignment (§5.1).** Every vreg index used
   anywhere is `< 2^31` and has a function-wide static type (param record or
   some defining instruction); all definitions of a vreg agree on
   `result_type`. Definite assignment is checked by the must-analysis of
   §5.1 — **not** by list order.
3. **Operand schemas.** Per-opcode rules of §4.2/§4.3 (operand presence,
   `dst = -1` rules, `src` sign rules, index bounds for `STATIC_ADDR`).
4. **Memory/GEP.** LOAD/STORE pointer and pointee types match; GEP result
   type equals base pointer type; GEP offset vreg (if any) is `ISIZE`.
5. **CAST pairs.** (`type(src1)` → `result_type`) is in the
   `TYPE_SYSTEM.md` §5 table (identical-type casts allowed).
6. **CALL/RET.** §4.4/§4.5 checks (index bounds, arg count = `CallArgs.count`
   = callee param count, exact arg types, RET value type, COND_BR bool).
7. **No target leakage.** No opcode outside §4.2, no physical register
   numbers anywhere (vreg ids are per-function logical indices only), no
   section names or offsets in statics.

Failure of any rule = internal compiler error with the instruction/block
location; the verifier never guesses or repairs.

### 5.1 Definite-assignment analysis (the corrected rule)

Session 01.1 rule 2 said a use is valid if the vreg is "defined … before
the block that uses it in entry order **[definition dominates use within
the linearized block list]**". That is incorrect for arbitrary CFGs: list
order is neither dominance nor reachability (a use in a loop head of a
vreg defined only in the loop body is invalid on the first iteration yet
"defined earlier in the list" in some orders; a use in the second branch
of a diamond of a vreg defined only in the first branch is invalid yet may
precede it in list order). The normative rule is a standard **must**
(definite-assignment) dataflow analysis, because the IR is non-SSA:

- **Universe:** all vreg ids defined in the function (params + all
  instructions' `dst ≥ 0`, in reachable blocks for path purposes; see
  unreachable rule below).
- **Entry availability:** at entry-block start, the available set is exactly
  the parameter vregs. (Params are definitions before the entry block.)
- **Transfer:** process a block's instructions in order. For each
  instruction: every *used* vreg (`src1/src2` where the opcode reads a
  vreg, CALL arg vregs, and the terminator value at block end) must be in
  the current available set; then, if `dst ≥ 0`, add `dst`. A self-referring
  `x = …x…` therefore requires a prior definition of `x`.
- **Meet:** `IN[B] = ⋂ OUT[P]` over **reachable** predecessors P (a block
  whose predecessors are all unreachable is itself unreachable).
  `OUT[B] = transfer_B(IN[B])`. `IN[entry] = params` permanently.
- **Iteration:** start every `OUT` at the full universe, iterate in reverse
  postorder until no set changes (monotone shrinking intersection —
  terminates; sets only shrink from ⊤). Then check each use against its
  point's available set.
- **Loops/back edges:** handled by the fixpoint: a vreg defined only inside
  a loop body is not in `IN[loop_head]` (the entry→head path lacks it), so
  a head use is rejected — correctly. Initializing before the loop makes
  it available on all paths.
- **Unreachable blocks:** exempt from the path condition (no entry path
  exists), but rules 1, 3–6 apply, their defined vregs join the universe
  for typing (rule 2 typing half), and their *uses* must name vregs defined
  somewhere in the function. This permits dead blocks the emitter may
  produce after `ret` without weakening reachable-code checking.
- **Function boundaries:** vregs never cross functions; CALL results are
  new definitions in the caller, args are uses in the caller. No analysis
  crosses a call.

Worked reject examples (fixtures §7): (a) diamond: `b1: %1=CONST` then
`BR b3`; `b2: %2=CONST` then `BR b3`; `b3: USE %1, USE %2` → `IN[b3] =
OUT[b1] ∩ OUT[b2]` lacks both → reject (both uses). (b) loop head uses
body-only vreg → reject. (c) undefined-anywhere vreg in dead block →
reject (typing half). Worked accept: head uses vreg defined before loop →
available via fixpoint.

## 6. Lowering, optimizer, backend consumption

Lowering is a tree walk (`compiler/ir/emit.s`): expressions emit into the
current block allocating fresh vregs; `if`/`while`/short-circuit create
blocks joined by explicit `BR`s; locals via §4.3 slots; string literals →
`STATIC_ADDR` + `CONST` length; module constants → `STATIC_ADDR` + `LOAD`.
Block creation order (hence ids and list order) is emission order starting
at entry id 0. The optimizer in v0.1.0 is the identity. Backends consume
the verified module read-only: `lower(ir_module, target) -> assembly_text`
(`ARCHITECTURE.md` §2); they may not mutate IR and must not assume emission
discipline beyond §5 validity (any verifier-valid module must lower).

Textual dump format (golden surface, frozen at M4): one function per
block group, header `fn <module>.<name>(<type> %<vreg>, …) -> <type> {`,
label line `<id>:`, instructions as `%d: <type> = OP … ; loc L:C`, terminator
line `BR <id> | COND_BR %v, <t>, <f> | RET [%v]`. Types render by name
(`i32`, `i32*`, `[u8; 5]`, struct name). Exact spacing is frozen by the M4
golden files; this paragraph fixes the information content.

## 7. IR validation test fixtures (M4; each must reject unless marked accept)

| # | Fixture | Expected |
|---|---|---|
| V1 | use of vreg defined nowhere | reject (rule 2 typing) |
| V2 | diamond §5.1(a) | reject both uses |
| V3 | loop-head use of body-only vreg | reject |
| V4 | vreg defined pre-loop, used in head and body | **accept** |
| V5 | duplicate block id | reject (rule 1) |
| V6 | block with terminator_kind 0 | reject |
| V7 | two terminators (terminator also present as Instr) | reject (rule 1: instr opcode for terminator is not in §4.2 non-terminator set — `BR`/`COND_BR`/`RET` as Instr opcodes do not exist) |
| V8 | BR/COND_BR target id nonexistent / -1 | reject |
| V9 | LOAD result type ≠ pointee; STORE value type ≠ pointee | reject |
| V10 | CALL arg count ≠ param count; arg type mismatch; callee index OOB; void call with dst ≥ 0 | reject each |
| V11 | RET value type ≠ return type; bare RET in i32 fn; RET with value in void fn | reject each |
| V12 | COND_BR value not bool; BR with term_value ≠ -1 | reject |
| V13 | invalid CAST pair (struct→float) | reject |
| V14 | opcode 99 / opcode 0 in instrs | reject |
| V15 | ALLOCA with VOID elem; STATIC_ADDR index OOB | reject |
| V16 | use in unreachable block of vreg defined in reachable code | **accept** |
| V17 | self-referring first definition (`%5 = ADD %5, %0` with %5 undefined) | reject |
| V18 | §8 example module | **accept**; dumps goldens |

## 8. Complete example (technically consistent end-to-end)

Module `main` (file `main.hyd`; module naming `LANGUAGE_SPEC.md` §1):

```hydrolang
fn add(a: i32, b: i32) -> i32 {
    return a + b
}

fn main() -> i32 {
    return add(40, 2)
}
```

Hydro IR (dump rendering, normative emitter discipline of §4.3 — params
are spilled to slots in the entry block, then restored by LOADs):

```text
fn main.add(i32 %0, i32 %1) -> i32 {
0:
  %2: i32* = ALLOCA i32 x1
  %3: i32* = ALLOCA i32 x1
  STORE %2, %0
  STORE %3, %1
  %4: i32 = LOAD %2
  %5: i32 = LOAD %3
  %6: i32 = ADD %4, %5
  RET %6
}
fn main.main() -> i32 {
0:
  %0: i32 = CONST 40
  %1: i32 = CONST 2
  %2: i32 = CALL main.add(%0, %1)
  RET %2
}
```

x86-64 GNU-as (`.intel_syntax noprefix`; SysV: args `edi, esi`, ret `eax`):

```asm
    .text
    .globl main__add
main__add:
    push rbp
    mov rbp, rsp
    mov eax, edi
    add eax, esi
    pop rbp
    ret
    .globl main
main:
    push rbp
    mov rbp, rsp
    mov edi, 40
    mov esi, 2
    call main__add
    pop rbp
    ret
```

AArch64 GNU-as (AAPCS64: args `x0, x1`, ret `x0`, 32-bit ops `w*`):

```asm
    .text
    .globl main__add
main__add:
    stp x29, x30, [sp, -16]!
    mov x29, sp
    add w0, w0, w1
    ldp x29, x30, [sp], #16
    ret
    .globl main
main:
    stp x29, x30, [sp, -16]!
    mov x29, sp
    mov w0, 40
    mov w1, 2
    bl main__add
    ldp x29, x30, [sp], #16
    ret
```

Expected native result on both targets (runtime `_start`, `ABI.md` §3):
process exit status **42**. This fixture is M5/M6 acceptance test #1.
The two backends consume the identical IR above; the ELF symbol for
`main.add` is `main__add` and for `main.main` is plain `main` (`ABI.md` §6).