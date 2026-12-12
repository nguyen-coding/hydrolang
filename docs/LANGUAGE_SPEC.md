# Hydrolang — Language Specification (v0.1.0 target)

Normative companion: `GRAMMAR.md` (syntax), `TYPE_SYSTEM.md` (types),
`MEMORY_MODEL.md` (memory). Status labels as in `PRD.md`.

## 1. Program structure [Approved]

- A program is a set of `.hyd` modules. A module is a sequence of imports
  and declarations (`docs/GRAMMAR.md`).
- Exactly one module defines the entry point `fn main() -> i32`.
- `import std.io` makes namespace `io` available (alias = last segment);
  identifiers are then used qualified (`io.println(...)`). Name resolution,
  shadowing, and cyclic-import rules: **[Proposed]** no shadowing of
  imports by locals; cyclic imports are an error.
- `pub` marks a declaration exported from its module; non-`pub`
  declarations are module-private. Cross-module access to a non-`pub`
  item is a compile error.

## 2. Statements and control flow [Approved]

Variables (`let` immutable / `var` mutable), constants, conditions
(`if`/`else`, condition must be `bool`), loops (`while`, condition `bool`),
blocks, `return`. No `for`/`break`/`continue` in v0.1.0 **[Proposed scope]** —
add only if the parser milestone shows they are nearly free; otherwise
[Future]. No exceptions; "basic error handling" in v0.1.0 means explicit
return-code/error-value propagation by programmer convention plus
compile-time diagnostics. `Result<T>` syntax is **[Unresolved]**.

## 3. Functions

Declared with `fn name(params) -> Type { … }`; omitted return type = `void`.
Recursion is permitted (native calls). Argument/return types checked
exactly (`TYPE_SYSTEM.md` §4). Calling a `void` function as a value is an
error. Function pointers: **[Unresolved]** (see `MEMORY_MODEL.md` §7).

## 4. Expressions

Arithmetic, comparison, boolean logic with the precedence in `GRAMMAR.md`;
operands must share numeric type (no implicit conversions). Pointers:
address-of `&`, dereference `*`, indexing, field access `.` — rules in
`MEMORY_MODEL.md`. String/char/int/float/bool literals per `GRAMMAR.md`.

## 5. Standard library (v0.1.0 minimum) [Proposed]

- `std.io.println(string_literal)` — writes the literal plus `'\n'` to
  stdout. Only string literals in v0.1.0 (length known at compile time);
  printing arbitrary values is [Future].
- Memory builtins `alloc`/`free` per `MEMORY_MODEL.md` §4 (mechanism
  **[Unresolved]**).
- Everything else in `std/` is placeholder until its milestone.

Runtime: the generated program is statically linked, entry `_start`,
no libc dependency in v0.1.0 (Linux syscall `write`/`exit` — `ABI.md`).
The `i32` returned from `main` becomes the process exit status.

## 6. Compilation model

`hydro file.hyd` (driver in `ARCHITECTURE.md`) compiles `.hyd` sources to a
native executable for the requested target (`x86_64-linux` or
`aarch64-linux`). Diagnostics carry file/line/column; a failed compile
produces no executable.

## 7. Reserved/future surface

Dataflow/reactive constructs, generics, closures, classes, exceptions,
traits/interfaces: **[Future]**. Keywords for them must not be silently
repurposed once this spec stabilizes (backward-compatibility rule,
engineering rules in the project brief).

## 8. Open specification questions (block their milestones)

1. Integer literal typing ladder (`TYPE_SYSTEM.md` §2).
2. Cast syntax/semantics and pointer provenance (`TYPE_SYSTEM.md` §6,
   `MEMORY_MODEL.md` §2).
3. Struct literal syntax (`GRAMMAR.md` §3).
4. `and/or/not` vs `&&/||/!` spelling; line-continuation rule.
5. Default allocator mechanism (`MEMORY_MODEL.md` §4).
6. Error-handling type (`Result<T>`?) beyond return codes.
