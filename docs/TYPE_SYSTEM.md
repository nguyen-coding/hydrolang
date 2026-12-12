# Hydrolang — Type System Specification

Status labels as in `PRD.md`. Alignment/size assume the LP64 Linux targets
(x86-64 SysV and AArch64 AAPCS64 on Linux are both LP64).

## 1. Principles [Approved]

- Static and strong typing: every expression has a compile-time type.
- No implicit conversion between incompatible numeric types. In particular
  no implicit int↔float, signed↔unsigned, or narrowing/widening conversion.
- Explicit conversion is **[Proposed]** via `cast<T>(expr)` (§6).

## 2. Primitive types [Approved set]

| Type | Size | Align | Representation |
|---|---:|---:|---|
| `void` | — | — | no value; only as function return / pointee marker |
| `bool` | 1 | 1 | 0 = false, 1 = true; any other byte is an invalid `bool` value (producing one is a type error; reading one via pointer cast is UB, §MEMORY_MODEL) |
| `char` | 1 | 1 | **[Proposed for v0.1.0]** one byte, unsigned range 0–255; character literals `'a'`, `'\n'`. Unicode is [Future]. |
| `i8` `i16` `i32` `i64` | 1/2/4/8 | 1/2/4/8 | two's complement signed |
| `u8` `u16` `u32` `u64` | 1/2/4/8 | 1/2/4/8 | unsigned |
| `f32` `f64` | 4/8 | 4/8 | IEEE 754 binary32/binary64 |
| `usize` `isize` | 8 | 8 | pointer-sized unsigned/signed (LP64) |

Integer literals: decimal, `0x` hex, `0b` binary **[Proposed]**; unsuffixed
literals take the type required by context, otherwise `i32` if they fit,
else `i64`/`u64` escalation (exact ladder **[Unresolved]** — must be fixed
before the type checker milestone). Float literals: decimal with `.` and
optional exponent; default `f64` **[Proposed]**.

## 3. Composite types [Approved]

### 3.1 Pointers
`T*` — size/align 8. `void*` is a generic pointer that must be cast before
dereference. Pointer arithmetic is **[Proposed]** scaled by pointee size and
only within/just-past-the-end of the originating array allocation
(bounds rule in `MEMORY_MODEL.md`).

### 3.2 Arrays
`[T; N]` fixed size, `N` a compile-time constant `usize`. Size = `N * sizeof(T)`
(rounded to `alignof(T)`, automatic since `sizeof` is a multiple of align).
Indexing `a[i]` requires `i: usize` **[Proposed]**; out-of-bounds access is UB
in v0.1.0 (no bounds checks — predictable cost; checked indexing is [Future]).

### 3.3 Structures
`struct Name { field: Type … }`. Layout **[Proposed, C-compatible]**:
fields in declaration order; each field placed at the next offset that is a
multiple of its alignment; struct alignment = max field alignment; struct
size rounded up to a multiple of its alignment. Both targets are
little-endian LP64, so this layout coincides on x86-64 and AArch64 for the
v0.1.0 primitive set (verify per `ABI.md` matrix before relying on it for
cross-compiled data exchange). No inheritance, no methods in v0.1.0
**[Approved scope]**; trailing packed layout is [Future].

## 4. Computations

- Arithmetic `+ - * / %`: operands must have identical numeric type
  **[Approved]** (after literal typing). Result type = operand type.
- Integer overflow (`+ - *`, negation of signed minimum): **[Proposed]**
  defined two's-complement wrap in v0.1.0 (predictable cost, no checks).
- Division/modulo: truncation toward zero on both architectures.
  Division or modulo by zero, and `INT_MIN / -1`: **[Proposed]** undefined
  behavior in v0.1.0 (x86-64 `idiv` traps; AArch64 `sdiv` returns `INT_MIN`
  — a known divergence listed in `ABI.md`).
- Comparisons `< <= > >= == !=`: identical operand types; signed vs unsigned
  comparison follows the type. Result `bool`.
- Boolean `&& || !`: operands and result `bool` only. Conditions in
  `if`/`while` must be `bool` — integers are not implicitly truthy.
- Assignment: `var` only; assigned value type must equal variable type.
- Function calls: argument types must match parameter types exactly.
- Return: returned value type must equal declared return type; `void`
  functions return no value and may use bare `return`.

## 5. Aliases, generics

Type aliases (`type X = T`) **[Unresolved]** — decide before/after v0.1.0.
Generics are **[Future]**.

## 6. Explicit casts [Proposed]

`cast<T>(expr)` performs checked-at-compile-time conversions between numeric
types and pointer/integer reinterpretations. Semantics of float↔int casts
(nearest/truncation, overflow) must be fixed (target: truncation toward zero;
out-of-range is UB **[Proposed]**) before the backend milestone. Cast syntax
is provisional in `GRAMMAR.md`.
