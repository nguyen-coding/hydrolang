# Hydrolang — Language Specification (v0.1.0, FROZEN Session 01.1)

- **Purpose:** program/module model, statements, functions, compilation/CLI.
- **Status:** FROZEN (HYD-DEC-004…012). Normative companions:
  `GRAMMAR.md`, `TYPE_SYSTEM.md`, `MEMORY_MODEL.md`,
  `RUNTIME_AND_STDLIB.md`. Status taxonomy in `PRD.md`.

## 1. Program structure [DECIDED]

- A program is a set of `.hyd` modules. A module is a sequence of imports
  and declarations (`docs/GRAMMAR.md`).
- Exactly one module defines the entry point `fn main() -> i32`.
- **Module naming [DECIDED — HYD-DEC-020]:** a user module's name is its
  source file's stem (basename without `.hyd`, e.g. `src/main.hyd` →
  module `main`). The stem must be a valid identifier and unique in the
  program (duplicate stems from different directories are a driver error).
  Library namespaces `std.*` are builtins, not files. Module names feed
  symbol mangling (`ABI.md` §6) and IR dump headers (`HYDRO_IR.md` §8).
- `import std.io` makes namespace `io` available (alias = last segment);
  identifiers are then used qualified (`io.println(...)`). Name resolution,
  shadowing, and cyclic-import rules: **[SPECIFIED]** no shadowing of
  imports by locals; cyclic imports are an error.
- `pub` marks a declaration exported from its module; non-`pub`
  declarations are module-private. Cross-module access to a non-`pub`
  item is a compile error.

## 2. Statements and control flow [DECIDED]

Variables (`let` immutable / `var` mutable), constants, conditions
(`if`/`else`, condition must be `bool`), loops (`while`, condition `bool`),
blocks, `return`. No `for`/`break`/`continue` in v0.1.0 **[DECIDED scope]** —
DEFERRED post-v0.1.0 (the frozen grammar has no such productions).
No exceptions; "basic error handling" in v0.1.0 means explicit
return-code/error-value propagation by programmer convention plus
compile-time diagnostics. `Result<T>` is DEFERRED (HYD-DEC-012).

## 3. Functions

Declared with `fn name(params) -> Type { … }`; omitted return type = `void`.
**Parameters are immutable bindings** (assignment to a parameter is a
semantic error; `GRAMMAR.md` §6, HYD-DEC-020). Recursion is permitted
(native calls). Argument/return types checked
exactly (`TYPE_SYSTEM.md` §4). Calling a `void` function as a value is an
error. Function pointers/types: DEFERRED (HYD-DEC-011).

## 4. Expressions

Arithmetic, comparison, boolean logic with the precedence in `GRAMMAR.md`;
operands must share numeric type (no implicit conversions). Pointers:
address-of `&`, dereference `*`, indexing, field access `.` — rules in
`MEMORY_MODEL.md`. String/char/int/float/bool literals per `GRAMMAR.md`.

## 5. Runtime and standard library [DECIDED — HYD-DEC-009]

Boundaries and mechanisms are specified in `RUNTIME_AND_STDLIB.md`.
Summary: `io.println(literal)` requires a string-**literal** argument and
is an ordinary call to Assembly stdlib `std_io__println(ptr, len) -> void`
(full contract `RUNTIME_AND_STDLIB.md` §2), linked only when `std.io` is
imported and referenced; `alloc`/`free`/`arena_reset` are runtime services (arena,
null-on-failure, `free` = no-op under the arena — `MEMORY_MODEL.md` §4).
Generated programs are statically linked, entry `_start`, no libc;
`main`'s `i32` result becomes the exit status (truncated to 8 bits).

## 6. Compilation model and CLI [DECIDED — HYD-DEC-010]

```text
hydro build [FILE.hyd | DIR] [--target x86_64-linux|aarch64-linux] [--output PATH]
hydro run   [FILE.hyd | DIR] [--target ...] [--output PATH]   # build, then exec the native binary as a child process
hydro check [FILE.hyd | DIR]                                 # lex+parse+semantic+IR only; no assembly/link
hydro version                                                # prints "hydro 0.1.0-alpha"
hydro help                                                   # prints usage
```

- `hydro run` compiles and executes the **native artifact** as a child
  process and returns its exit status. It is never an interpreter.
- Directory builds read `hydro.toml` (`RUNTIME_AND_STDLIB.md` §5).
- Diagnostics are `file:line:col: error: message` on stderr; the driver
  exits non-zero on any failure and leaves no partial executable.
- Only commands the implementation actually supports may be documented as
  working; until M9, `hydro --help` output is the source of truth.

## 7. Reserved/future surface

Dataflow/reactive constructs, generics, closures, classes, exceptions,
traits/interfaces: **[DEFERRED]**. Keywords for them must not be silently
repurposed once this spec stabilizes (backward-compatibility rule,
engineering rules in the project brief).

## 8. Resolved in Session 01.1 (was: open questions)

All six former open questions are DECIDED — see `DECISION_LOG.md`:
literal ladder + casts (`TYPE_SYSTEM.md` §2/§5), struct literals +
continuation + operator spelling (`GRAMMAR.md` §1/§3), allocator = arena
with allocator-specific `free` (`MEMORY_MODEL.md` §4), provenance
(`MEMORY_MODEL.md` §2), error handling = return codes in v0.1.0 with
`Result<T>` DEFERRED (HYD-DEC-012). Remaining openitems are experiments,
not contradictions: ABI verification at M0 (`ABI.md` §7, P1-1).
