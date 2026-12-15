# Hydrolang — Type System Specification (FROZEN for v0.1.0 — Session 01.1)

- **Purpose:** the static type system: types, compatibility, conversions,
  layout, and the type errors a checker must diagnose.
- **Scope:** v0.1.0 typed surface (function types deferred, §7).
- **Status:** FROZEN by HYD-DEC-005/006/011 (`DECISION_LOG.md`).
- **Verification:** type-checking test suites (`TESTING_STRATEGY.md` §2);
  not yet executed.

Alignment/size assume the LP64 Linux targets (x86-64 SysV and AArch64
AAPCS64 on Linux are both LP64).

## 1. Principles [DECIDED]

- Static and strong typing: every expression has a compile-time type.
- No implicit conversion between incompatible numeric types. In particular
  no implicit int↔float, signed↔unsigned, or narrowing/widening conversion.
- The only implicit typings are **literal typing** (§2) and **null** (§3.1).
- Explicit conversion is via `cast<T>(expr)` ONLY (§5).

## 2. Primitive types [Approved set]

| Type | Size | Align | Representation |
|---|---:|---:|---|
| `void` | 0 | 0 | no value; only as function return type / pointee marker (`void*`). Size/align 0 means it is never allocated; using it as a field/element/parameter type is a semantic error (§7) |
| `bool` | 1 | 1 | 0 = false, 1 = true; any other byte is an invalid `bool` value (producing one is a type error; reading one via pointer cast is UB, §MEMORY_MODEL) |
| `char` | 1 | 1 | **[DECIDED v0.1.0]** one byte, unsigned range 0–255 — a distinct type from `u8` (no implicit `char`↔`u8` conversion; use `cast`). Character literals `'a'`, `'\n'`. Unicode is DEFERRED. |
| `i8` `i16` `i32` `i64` | 1/2/4/8 | 1/2/4/8 | two's complement signed |
| `u8` `u16` `u32` `u64` | 1/2/4/8 | 1/2/4/8 | unsigned |
| `f32` `f64` | 4/8 | 4/8 | IEEE 754 binary32/binary64 |
| `usize` `isize` | 8 | 8 | pointer-sized unsigned/signed (LP64) |

**Literal typing [DECIDED — HYD-DEC-005]:** integer literals take the type
required by context if the literal fits that type; otherwise the
context-free ladder applies: fits `i32` → `i32`; else fits `i64` → `i64`;
else fits `u64` → `u64`; else a compile error (literal out of range).
Hex/binary literals follow the same rule (negative hex is written with
unary `-`, e.g. `-0x1`). If a context type exists but the literal does not
fit it, that is a type error — literals never silently widen/narrow.
Float literals: take context type (`f32`/`f64`) if present and the value
is representable, else default `f64`. Char literals have type `char`;
string literals have type `[u8; N]` conceptually (N = decoded byte length)
but are usable only as `std.io.println` arguments in v0.1.0 — the compiler
materializes them as read-only statics addressed by `ptr`+`len`
(`HYDRO_IR.md` §4.2 `STATIC_ADDR`; no string variables — DEFERRED). Module
constants may not be initialized with string literals in v0.1.0 (their
type `[u8; N]` cannot be cast/stored as a value type here; `println` is
the only consumer). Bool literals `true`/`false` have type `bool`.

## 3. Composite types [DECIDED]

### 3.1 Pointers
`T*` — size/align 8. `void*` is a generic pointer that must be cast before
dereference. The null pointer literal `null` has no type of its own and is
assignable to any pointer type; its representation is all-bits-zero on both
targets. Pointer arithmetic (`ptr + int`, `ptr - int`, `ptr - ptr`) is
**[DECIDED]** scaled by pointee size, requires the integer operand to be
`isize` (or an integer literal), and is valid (`MEMORY_MODEL.md` §2) only
within / just-past-the-end of the originating array object. Pointer
comparison `< <= > >=` is defined only within one array object; `== !=`
is defined for all pointer values.

### 3.2 Arrays
`[T; N]` fixed size, `N` an integer literal (grammar). Size =
`N × (size of T)` (written `sizeof(T)` below as specification notation —
there is no `sizeof` operator in the v0.1.0 grammar). Indexing `a[i]` requires `i` to have type `usize`
exactly — an `i32` index is a type error (use `cast<usize>(i)` or a
literal). Arrays are not assignable as whole values in v0.1.0 (element
assignment only); out-of-bounds access is UB (no bounds checks —
predictable cost; checked indexing is DEFERRED).

### 3.3 Structures
`struct Name { field: Type … }`. Layout **[DECIDED, C-compatible]**:
fields in declaration order; each field placed at the next offset that is a
multiple of its alignment; struct alignment = max field alignment; struct
size rounded up to a multiple of its alignment. Both targets are
little-endian LP64, so this layout coincides on x86-64 and AArch64 for the
v0.1.0 primitive set (to be probe-verified in M8, `ABI.md` §7).
Example: `struct P { a: u8, b: i32, c: u8 }` → offsets a=0, b=4, c=8,
align 4, size 12. No inheritance, no methods in v0.1.0; packed layout is
DEFERRED. A struct type may not contain itself by value (infinite size) —
only via pointer.

## 4. Computations

- Arithmetic `+ - * / %`: operands must have identical numeric type
  **[DECIDED]** (after literal typing). Result type = operand type.
- Integer overflow (`+ - *`, negation of signed minimum): **[DECIDED]**
  defined two's-complement wrap in v0.1.0 (predictable cost, no checks).
- Division/modulo: truncation toward zero; `%` sign follows the dividend
  (C semantics) on both architectures. Division or modulo by zero, and
  `INT_MIN / -1`: **undefined behavior** in v0.1.0 (x86-64 `idiv` traps;
  AArch64 `sdiv` returns `INT_MIN` — divergence in `ABI.md` §5).
- Floating-point: IEEE 754 binary32/64, round-to-nearest-even for
  arithmetic; comparisons with NaN follow IEEE (`==` false, `!=` true,
  orderings false). `%` is **not** defined for floats (type error).
- Comparisons `< <= > >= == !=`: identical operand types; signed vs unsigned
  comparison follows the type. Result `bool`.
- Boolean `&& || !`: operands and result `bool` only. Conditions in
  `if`/`while` must be `bool` — integers are not implicitly truthy.
- Assignment: `var` only (parameters and `let`/const bindings are
  immutable — `GRAMMAR.md` §6); assigned value type must equal variable type.
- Function calls: argument types must match parameter types exactly.
- Return: returned value type must equal declared return type; `void`
  functions return no value and may use bare `return`.

## 5. Compatibility and conversion tables [DECIDED — HYD-DEC-006]

**Assignment compatibility:** `T` is assignable to `T` (identical types)
only, plus: `null` → any `T*`, and integer/float literals per §2.
Structs are assignable by value (field-wise copy) only to the identical
struct type. Function arguments and returns follow assignment rules.

**`cast<T>(expr)` conversion table** (explicit casts are never rejected for
"incompatible" pairs below; any pair not listed is a compile error):

| From → To | Semantics |
|---|---|
| int → int (any width/sign, incl. `char`/`bool` as u8) | modulo 2^width truncation; sign-extension when widening from a signed source, zero-extension from unsigned/`char` |
| int → float | round-to-nearest-even |
| float → int | truncation toward zero; out-of-range or NaN is **UB** |
| float → float | IEEE rounding to target precision |
| int → `bool` | 0 → `false`, any nonzero → `true` |
| `bool` → int | `false`→0, `true`→1 |
| `T*` → `void*`, `T*` → `U*` | allowed; dereferencing `U*` is valid only if the object actually holds a `U` (provenance, `MEMORY_MODEL.md` §2) |
| pointer → `usize`/`isize` | address as integer |
| `usize`/`isize` → pointer | provenance-restricted (`MEMORY_MODEL.md` §2) |
| `char` ↔ `u8`, `char` → i16+ | as int→int above |

## 6. Type-checking errors (examples)

```hydrolang
var a: i32 = 1.5            // ERROR: float literal not assignable to i32 (use cast<i32>(1.5))
var b: i32 = 1
var c: u32 = b              // ERROR: i32 not assignable to u32 (use cast<u32>(b))
fn f(x: i32) -> i32 { return x }
let y: i32 = f("s")         // ERROR: argument type mismatch
let arr: [i32; 3] = [1, 2, 3]  // ERROR in v0.1.0: no array literals (DEFERRED)
```

## 7. Deferred type features [DECIDED — HYD-DEC-011]

Function types / function pointers, type aliases (`type X = T`), generics,
array literals, string variables: **DEFERRED** post-v0.1.0. They have no
grammar production in v0.1.0; encountering them is a syntax/semantic error,
never a silent acceptance. `void` may not be used as a value, array
element, struct field, or parameter type.
