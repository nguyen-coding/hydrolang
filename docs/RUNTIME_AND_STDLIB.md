# Hydrolang — Runtime and Standard Library Specification (FROZEN Session 01.1)

- **Purpose:** draw the exact boundary between compiler intrinsics,
  compiler-generated operations, runtime services, the standard library,
  and platform interfaces; define the minimum runtime of a program.
- **Status:** SPECIFIED (HYD-DEC-009/010). Nothing here is implemented.
- **Verification:** M7 (memory foundation), M8 (core stdlib) tests.

## 1. The five layers [DECIDED]

| Layer | Where it lives | Examples | Linked when |
|---|---|---|---|
| **Compiler intrinsics** | Compiler itself; no callable code in the program | `cast<T>(x)` (IR `cast` op), literal typing | n/a — compile-time only |
| **Compiler-generated operations** | Inline code the backend emits at each use site | Integer division sequence, struct copy, array indexing `base + i*elemsize`, string-literal materialization (`.rodata` + length constant) | always (inline, no call) |
| **Runtime services** | `runtime/` Assembly objects, per-arch | `_start` + exit path, arena `hydro_rt_alloc` / `hydro_rt_free` / `hydro_rt_arena_reset` | `_start`: always. Allocator trio: only if the program references `alloc`/`free`/`arena_reset` |
| **Standard library** | `std/` Assembly objects, per-arch | `std_io__println(ptr, len)` | only if the corresponding `import std.<mod>` is present **and** a symbol from it is referenced |
| **Platform interface** | Linux syscalls via `ABI.md` §2/3 | `write`, `exit`, `mmap` (arena growth) | used internally by the layers above; never called directly from Hydrolang source in v0.1.0 |

**Production vs tooling [DECIDED]:** layers 3–4 are production code and are
Assembly. There are no interpreted parts of a generated program. Shell
scripts, assemblers, linkers, emulators, and ELF inspectors are
development *tooling* only and never ship inside generated executables.

## 2. `std.io.println` — mechanism resolved [DECIDED — HYD-DEC-009]

`io.println("Hello")` after `import std.io` is an **ordinary call to the
Assembly standard-library function** `std_io__println(ptr: u8*, len: usize) -> void`
implemented per-target in `std/io_x86_64.s` / `std/io_aarch64.s`. The
compiler's only special handling is materializing the string literal
(`STATIC_ADDR` to `.rodata` + compile-time `usize` length constant, `HYDRO_IR.md`
§4.2) — that part is a compiler-generated operation, not an intrinsic. It is
**not** a compiler intrinsic and **not** a runtime service.

**Normative contract (HYD-DEC-019):**

| Aspect | Rule |
|---|---|
| Source form | `io.println(<string-literal>)` — exactly one argument, and it must be a string **literal** node (semantic check). Any other argument (variable, expression, number) is a compile error in v0.1.0; printing variables/numbers is DEFERRED. |
| Assembly signature | `std_io__println(ptr: u8*, len: usize) -> void` following the platform ABI (x86-64: `rdi, rsi`; AArch64: `x0, x1`). No return value is used by callers. |
| Output | writes `ptr[0..len]` then one `'
'` byte to fd 1, via the Linux `write` syscall (x86-64 nr 1, AArch64 nr 64). Unbuffered: bytes reach the kernel before any following output; no flush concept exists. |
| Partial writes | **loop mandatory:** repeat `write` on the unwritten remainder until all bytes (string + newline) are written. A short write then compliant retry is the normal pipe case and is tested (M8, >64 KiB string). |
| Errors | if `write` returns ≤ 0 (error or zero), the function **stops and returns normally**, dropping the remainder. It never traps, never retries infinitely, and reports nothing — `println` is `void` and failures surface only as missing output (documented behavior, tested at M8 by fd-closed harness). |
| Allocations | none (see `MEMORY_MODEL.md` §4.3 catalog). |
| Callee-saved | preserves all platform callee-saved registers (§ABI §2); clobbers only caller-saved. |

## 3. Minimum runtime of a basic executable [DECIDED]

A hello-world program's executable contains: the user's `main` object,
`runtime/_start_<arch>.s` (calls `main`, `exit` syscall), and — because it
imports `std.io` — `std/io_<arch>.s`. No allocator, no libc, no dynamic
loader, no initialization beyond `_start`: there are no global constructors,
no TLS, no `.init_array` entries in v0.1.0. Static data is pure `.data` /
`.rodata` / `.bss` emitted by the backend. Panic/failure behavior v0.1.0:
allocation failure returns `null` (§MEMORY_MODEL §4); there is no panic
facility — division-by-zero and invalid dereferences are UB (hardware
faults propagate naturally, documented as UB).

## 4. Allocator runtime [DECIDED — HYD-DEC-008]

`runtime/alloc_<arch>.s` implements the arena over `mmap` chunks:
initial chunk 64 KiB (page-rounded), growth = max(64 KiB, request rounded
to 4096); bump pointer + chunk list in `.bss`; `hydro_rt_alloc(size, align)`
aligns the bump pointer, returns `null` if `mmap` fails (x86-64 nr 9,
AArch64 nr 222 — `ABI.md` R3/R4); `hydro_rt_free` is a no-op (arena
semantics, `MEMORY_MODEL.md` §4.2); `hydro_rt_arena_reset` releases chunks
with `munmap` (x86-64 nr 11, AArch64 nr 215 — verify at M7). Exact chunk
parameters are implementation constants recorded in the `.s` header
comments and a decision-log amendment if changed — the *semantics* above
are frozen.

## 5. Project configuration: `hydro.toml` [DECIDED — HYD-DEC-010]

```toml
[project]
name = "my-app"
version = "0.1.0"

[target]
arch = "x86_64-linux"        # or "aarch64-linux"

[build]
entry = "src/main.hyd"
output = "my-app"            # optional; default = project name
```

- `hydro.toml` at the project root is the single declarative config the
  driver reads for `build`/`run` (CLI spec in `LANGUAGE_SPEC.md` §6).
  Unknown keys are an error (driver diagnostics), not silently ignored.
- A missing/invalid `hydro.toml` when building a directory is an error;
  single-file builds (`hydro build file.hyd`) need no config.
- The repository ships `hydro.toml.example` (not a live `hydro.toml`) until
  `hydro` exists to consume it — do not claim the example is validated.
- TOML is a *format*, not a production component: the driver parses this
  fixed subset by hand in Assembly (no TOML library dependency).

## 6. Standard library surface (v0.1.0) [DECIDED]

- `std.io.println(literal)` — M8. Only stdlib module in v0.1.0 core.
- `alloc` / `free` / `arena_reset` — runtime services (§4), exposed to
  Hydrolang as builtins (no import needed); classified runtime, not std.
- Everything else (`std.mem` zeroing, formatting, collections): DEFERRED
  post-v0.1.0. The library is modular: importing nothing links nothing.
- **Allocation-visibility rule:** any future stdlib function that allocates
  heap memory must state `allocates: yes (≤ N bytes / unbounded)` in its
  contract here, in the same change that adds it. Silent allocation in a
  library API is prohibited (`MEMORY_MODEL.md` §1/§4.3).
- **Link-on-use mechanism (normative):** the driver links `std/io_<arch>.o`
  iff the checked program contains an import of `std.io` **and** at least
  one resolved `std_io__println` reference (reachability irrelevant); it
  links the allocator trio iff any of `alloc`/`free`/`arena_reset` is
  referenced in the checked AST. `_start` is always linked. Unreferenced
  objects are never linked, and `nm` absence is the M8 test.
