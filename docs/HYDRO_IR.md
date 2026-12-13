# Hydrolang — Hydro IR Specification (FROZEN Session 01.1)

- **Purpose:** the architecture-independent boundary between frontend and
  backends — small enough to implement in Assembly, complete enough for
  every v0.1.0 construct.
- **Status:** SPECIFIED (HYD-DEC-013). Not implemented; textual dump is the
  golden-test surface from M4 onward.
- **Verification:** IR validation tests (`TESTING_STRATEGY.md`), M4.

## 1. Design principles

Non-SSA, three-address, virtual registers, basic blocks with explicit
terminators (ADR-003). No physical registers, no syscall numbers, no
`idiv`/trap semantics, no target types. Integer widths and float kinds only.
The overflow/division semantics of the source language (`TYPE_SYSTEM.md`
§4) are carried by opcode choice (signed vs unsigned variants), never by
target quirks.

## 2. Types in IR

Every value has a `type_id` into the module **type table** (interned):

```text
type_id 0..: VOID BOOL CHAR I8 I16 I32 I64 U8 U16 U32 U64 F32 F64 USIZE ISIZE
             PTR(elem_type_id) | STRUCT(struct_id) | ARRAY(elem_type_id, len)
```

Struct table entry: `{ name_ptr, field_count, fields: (name_ptr, type_id,
offset: i64)[] , size: i64, align: i64 }` — offsets computed once by the
semantic/layout pass (`TYPE_SYSTEM.md` §3.3), shared verbatim by backends.
Pointer size assumed 8 (LP64 targets, `ABI.md` §4).

## 3. Memory layouts (Assembly-implementable; 8-byte aligned structs)

```text
Instr (24 bytes):  u8 opcode | u8 type_tag | u16 pad | i32 dst | i32 src1 |
                   i32 src2 | i64 imm        (float consts: imm = IEEE bits)
BasicBlock:        i64 id | ptr instrs | u64 instr_count | ptr next_block |
                   u8 terminator_kind (0=br,1=cond_br,2=ret) | i8 pad[7] |
                   i64 term_target | i64 term_target2 | i64 term_value_vreg
IRFunction:        ptr name | u64 param_count | param vregs/type_ids[] |
                   i64 return_type_id | ptr first_block | ptr next_fn | loc
IRModule:          ptr type_table | ptr struct_table | ptr functions |
                   ptr globals (name,type_id,static offset) | ptr next
VReg numbering:    params are vregs 0..n-1; temporaries allocated in
                   increasing order per function; -1 = unused field.
SourceLoc (16 bytes): u32 file_id | u32 line | u32 col | u32 byte_offset
   Every Instr and IRFunction carries one (field `loc` in file headers).
```

## 4. Opcodes (minimal set; opcode numbers frozen in `compiler/ir/ir.s` header)

| Class | Opcodes | Notes |
|---|---|---|
| Constants | `CONST` | `imm` holds int value or IEEE bits per `type_tag` |
| Int arith | `ADD SUB MUL SDIV UDIV SMOD UMOD NEG` | wrap semantics; div-by-zero UB at language level |
| Float arith | `FADD FSUB FMUL FDIV` | IEEE, round-to-nearest |
| Compare | `ICMP_EQ NE LT LE GT GE` (sign from `type_tag`), `FCMP_*` | result `bool` |
| Logic | `AND OR NOT` | `bool` operands only; short-circuit lowered to blocks by IR emitter |
| Memory | `ALLOCA` (stack slot, `imm`=size, align in src1 type), `LOAD`, `STORE`, `GEP` (`dst = src1 + imm` **bytes**) | struct/array access = `GEP` with layout byte offset, then `LOAD/STORE` |
| Conversion | `CAST` | semantics = `TYPE_SYSTEM.md` §5 table (src type from src1's def, dst type = instr type) |
| Call | `CALL` (`src1` = function index, args = vreg list in `imm`-counted side array) | args/results per ABI classification done by backend |
| Terminators | `BR`, `COND_BR` (src1 = bool vreg), `RET` (src1 = value vreg or -1 for void) | exactly one, last in block |

Array indexing lowers (frontend) to: `idx_ext = CAST<ISIZE>(idx)`;
`byte_off = MUL idx_ext, elem_size` (layout-table constant);
`elem_ptr = GEP base, byte_off`; `LOAD`. Struct field `s.f` lowers to
`GEP &s, field_offset(f)` (layout-table constant) then load.
`&&`/`||` lower to `COND_BR` blocks (short-circuit is observable:
right operand must not evaluate when decided).

## 5. Validation rules (IR verifier, M4)

1. Every block ends with exactly one terminator; terminator targets exist.
2. Every used vreg is defined in the function (as param or by an instr)
   before the block that uses it in entry order **[v0.1.0 approximation:
   definition dominates use within the linearized block list]**.
3. `LOAD/STORE/GEP` types are pointer/`ALLOCA` compatible; `CAST` pairs
   are in the `TYPE_SYSTEM.md` §5 table.
4. `CALL` arg count/types match the callee signature; `RET` type matches.
5. No target-specific values anywhere (verifier rejects opcode ≥ target range).

## 6. AST → IR lowering, optimization, backend consumption

Lowering is a tree walk in `compiler/ir/emit.s`: expressions emit instrs
into the current block allocating fresh vregs; `if`/`while` create blocks
(entry/then[/else]/join, loop head/body/exit) — exact block naming
`L<fn>_<n>` in dumps. The optimizer in v0.1.0 is the identity function
(M9 may add passes; passes must preserve the validation rules and be
individually toggleable + golden-tested). Backends consume
`lower(ir_module, target) -> assembly_text` (`ARCHITECTURE.md` §2):
read type/struct tables for sizes/offsets, allocate vregs (§ARCHITECTURE
register allocation), emit per `ABI.md` dialects. Backends never mutate IR.

## 7. Complete example (technically consistent end-to-end)

Source:

```hydrolang
fn add(a: i32, b: i32) -> i32 {
    return a + b
}

fn main() -> i32 {
    return add(40, 2)
}
```

Tokens (kind:text, loc omitted): `fn add ( a : i32 , b : i32 ) -> i32`
`{ return a + b } fn main ( ) -> i32 { return add ( 40 , 2 ) }`

AST: `Module[ Function(add, params[(a,i32),(b,i32)], ret=i32,
Block[Return(BinOp(+, Var(a), Var(b)))]),
Function(main, [], ret=i32, Block[Return(Call(add, [40, 2]))]) ]`

Hydro IR (text dump format frozen for golden tests):

```text
fn main__add(a: i32, b: i32) -> i32 {
  entry:
    %3: i32 = ADD %0, %1        ; loc 2:12
    RET %3
}
fn main() -> i32 {
  entry:
    %0: i32 = CONST 40
    %1: i32 = CONST 2
    %2: i32 = CALL main__add(%0, %1)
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
