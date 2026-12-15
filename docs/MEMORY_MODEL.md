# Hydrolang — Memory Model Specification (FROZEN for v0.1.0 — Session 01.1)

- **Purpose:** precise, implementable memory semantics: regions, lifetimes,
  validity, ownership, alignment, allocator contracts.
- **Scope:** generated-program memory. Compiler-internal memory is §8.
- **Status:** FROZEN by HYD-DEC-007/008 (`DECISION_LOG.md`). Safety note:
  unrestricted raw pointers are supported, so Hydrolang v0.1.0 does **not**
  promise complete memory safety — validity rules below define what is UB.
- **Verification:** memory test suite (`TESTING_STRATEGY.md` §2), M7/M8.

## 1. Principles [DECIDED]

- Explicit manual memory management. No garbage collector. No hidden heap
  allocations in generated code (no allocation unless the source performs
  an explicit allocation operation).
- Memory kinds: **stack** (automatic, function-scope), **static** (module
  scope / globals / literals, program lifetime), **heap** (explicit
  alloc/free through an allocator interface).
- Alignment of every type is defined in `TYPE_SYSTEM.md`; a pointer to `T`
  obtained soundly is aligned for `T`.

## 2. Pointers and validity [DECIDED — HYD-DEC-007]

- A pointer value is one of: null (`null`, typed per context), pointer to a
  live object, one-past-the-end of an array object, or a dangling pointer
  (after its object is deallocated or its stack frame returns).
- **Dereferencing** null, dangling, misaligned, or out-of-object pointers is
  undefined behavior (UB). The compiler inserts no checks in v0.1.0.
- **Deallocation validity** is allocator-specific (§4): for the v0.1.0
  arena, `free` is a no-op for any arena base pointer; freeing stack/static
  memory or a non-base pointer is UB under every allocator.
- Pointer comparison: `<`, `<=`, `>`, `>=` only meaningful within one array object;
  cross-object ordering is unspecified. Equality anywhere is defined.
- **Pointer arithmetic range:** forming a pointer more than one element
  past the end of its provenance object (by `p + i`, `p - i`, indexing) is
  UB. Integer overflow in the *index/offset computation itself* (byte
  offset wraps) makes the formed pointer unspecified — dereferencing it
  is UB. No wraparound is defined or checked in v0.1.0.
- **Provenance [DECIDED]:** every pointer carries provenance of the object
  it was derived from (allocation, `&object`, array element). Dereferencing
  a pointer is valid only within its provenance object. A pointer→integer
  cast preserves provenance in the integer; an integer→pointer cast
  restores it **only** if the integer came (without arithmetic change to
  the address bits) from that object; any other manufactured pointer
  (e.g. from a literal integer) has no provenance and dereferencing it is
  UB in the model (in practice, whatever the machine does). Pointer casts
  `T*`→`U*` keep provenance; dereferencing as `U` requires the object to
  actually hold `U` (via `void*` round-trip from `alloc`).

## 3. Lifetimes and ownership

- Stack objects live until the enclosing function returns. Taking the
  address of a stack object and letting it escape the function creates a
  dangling pointer on return — UB **[DECIDED]** (no borrow checker in
  v0.1.0; ownership is by convention/documentation, not enforcement).
- Static objects live for the whole program.
- Heap (arena) objects live from allocation until the arena is reset or
  the program ends (§4) — individual `free` does not end their lifetime
  under the arena allocator.
- **Ownership [DECIDED convention]:** the component that allocates owns;
  ownership transfer is explicit in code/comments and function contracts.
  No move semantics, no destructors in v0.1.0. Aliasing: two pointers may
  alias the same object freely; writes through one are visible through
  the other (no `restrict`-style guarantees in v0.1.0).
- Leaks (never-reclaimed arena memory) are permitted by the model
  (programmer error, not UB) but are a defect tests should catch.

## 4. Allocators [DECIDED — HYD-DEC-008]

### 4.1 Design evaluation

| Design | Individual reclaim | Complexity (Assembly) | Verdict for v0.1.0 |
|---|---|---|---|
| Page allocator (`mmap` per alloc) | yes (via `munmap`) | high cost per alloc, page waste | Rejected as the *sole* design; used as the arena's growth mechanism |
| **Arena (bump) over `mmap` chunks** | **no — wholesale reset only** | **lowest; tiny runtime** | **SELECTED for v0.1.0** |
| Fixed-buffer allocator (static byte array) | no | lowest, but hard size cap | Rejected (arbitrary programs exceed any cap) |
| Pool allocator (fixed-size blocks) | yes | medium; size-class waste | DEFERRED (post-v0.1.0 experiment) |
| General free-list heap | yes | highest | DEFERRED (post-v0.1.0 experiment) |

### 4.2 General allocator API (allocator-parameterized semantics)

Builtin signatures (predeclared by the compiler — **not** declarations
the user writes; user code only calls them):

```text
alloc(size: usize, align: usize) -> void*    // runtime service, RUNTIME_AND_STDLIB.md
free(ptr: void*) -> void
arena_reset() -> void                        // arena allocator only
```

- `alloc` returns memory aligned to `align` (must be a power of two;
  non-power-of-two `align` is UB), or `null` on failure — it never traps
  **[DECIDED failure behavior]**. Callers must check for `null` before use.
- **`free` semantics are allocator-defined — never assume reclamation:**
  - *Arena (v0.1.0 default):* `free(ptr)` is a **no-op** for any pointer
    returned by `alloc`; memory is reclaimed only by `arena_reset()` or
    program exit. `free(null)` is also a no-op. Double-`free` is a no-op.
    The object remains valid and usable after `free` until reset.
  - *General heap (DEFERRED design):* `free` would reclaim the object;
    use-after-free and double-free would be UB. **Code must not rely on
    either behavior until its allocator is the linked one.**
- `arena_reset()` (arena only) invalidates every arena pointer; using any
  of them afterwards is UB. Calling it with the general allocator is a
  link-time/runtime error **[DECIDED: v0.1.0 links only the arena]**.
- Custom/pluggable allocators (function-struct interfaces) are DEFERRED;
  v0.1.0 links exactly one allocator: the arena, and only into programs
  that reference `alloc`/`free`/`arena_reset` (`RUNTIME_AND_STDLIB.md`).
- Arrays/structs on the heap are allocated by the programmer with an
  explicit byte size and alignment, e.g. `cast<Point*>(alloc(8, 4))` for a
  pair of `f32` — there is no `new`/constructor and no zero-initialization
  guarantee: `alloc` memory is **uninitialized**. Explicitly zeroing is
  the caller's job (loop or future `std.mem`).
- Dynamic structures that grow allocate a new arena block and copy —
  the language provides no hidden growth or reallocation in v0.1.0.

### 4.3 Allocator edge semantics [DECIDED — HYD-DEC-019]

`alloc(size, align)` (normative for the v0.1.0 arena; violations of a
*precondition* are UB, everything else is defined):

| Case | Result |
|---|---|
| `align` not a power of two, or `align = 0` | **UB** (caller precondition) |
| `align` a power of two > 4096 | `null` (unsupported alignment, defined failure) |
| `size = 0` (valid align) | `null` (defined; callers must not require a unique zero-size pointer) |
| `size + align` overflow, or rounded request > arena maximum chunk policy | `null` (runtime-checked; never wraps) |
| `mmap` failure during growth | `null`; arena state unchanged (previous allocations remain valid) |
| otherwise | aligned, uninitialized block; bump advances past the block (alignment padding before it is permanently wasted until reset) |

- **Growth:** if the current chunk's remaining space (after alignment)
  is < `size`, the remainder is wasted and a new chunk is `mmap`ed with
  length `max(64 KiB, round_up(size + align − 1, 4096))`. Chunks are
  retained in a singly-linked list in `.bss` (`runtime/alloc_<arch>.s`).
- **`arena_reset()`:** `munmap`s **every** chunk and clears the list and
  bump cursor; the next `alloc` mmaps a fresh chunk. All prior arena
  pointers are invalidated at the reset (use = UB). Reset on an empty
  arena is a defined no-op. (Retaining and rewinding the first chunk was
  considered and rejected: munmap-all is simpler to verify and keeps one
  code path.)
- **`free(p)` runtime behavior:** the v0.1.0 implementation ignores its
  argument entirely (no-op). Language-level validity (§2): defined for
  `null` and for any pointer previously returned by `alloc` (any number of
  times, before reset); UB for stack/static/interior/dangling-after-reset
  pointers. Because the implementation cannot check provenance, UB here is
  a language-model statement, exactly like other §2 UB — the machine
  behavior (nothing happens) is nevertheless fully defined.
- **No hidden allocations (complete catalog):** in generated code the only
  operation that can allocate heap memory is an explicit source call to
  `alloc` (plus the arena's own `mmap` growth inside it). Function calls,
  struct copy, array indexing, string literals, `println`, and error paths
  allocate nothing. Compiler-generated operations (`RUNTIME_AND_STDLIB.md`
  §1) use stack/static storage only. Any future library function that
  allocates must say so in its contract (`RUNTIME_AND_STDLIB.md` §6 rule).
- **Alignment guarantee:** a successful `alloc(size, align)` returns a
  pointer whose address is a multiple of `align` — for both targets,
  including when the bump cursor must skip padding to reach it.

## 5. Strings

String literals are static read-only byte arrays with a compile-time-known
length **[DECIDED v0.1.0]**. No implicit heap-allocated strings; building a
string dynamically requires explicit `alloc` by the programmer.
Modifying a literal is UB.

## 6. Examples (consistent with the frozen semantics)

```hydrolang
fn make_pair() -> i32* {
    let p: i32* = cast<i32*>(alloc(4, 4))   // arena allocation, uninitialized
    if p == null {
        return null                          // alloc failure: null, never traps
    }
    *p = 41
    return p                                 // ownership transfers to caller
}

fn use_it() -> i32 {
    var p: i32* = make_pair()
    free(p)            // arena: NO-OP — *p is still valid after this line
    return *p + 1      // 42 — valid until arena_reset()
}
```

Invalid:

```hydrolang
fn bad() -> i32* {
    var x: i32 = 7
    return &x   // ESCAPES a stack object: becomes dangling on return -> UB
}
```

## 7. Compiler-internal memory (implementation note)

The compiler itself (written in Assembly) uses the same discipline: front-end
data structures (tokens, AST, IR) are allocated from a compiler arena that is
released wholesale (process exit or explicit reset), never per-node freed in
v0.1.0 **[DECIDED]**. See `ARCHITECTURE.md` §5.

## 7.1 Memory tests (M7/M8; `TESTING_STRATEGY.md` §2 category 9)

| # | Test | Expected |
|---|---|---|
| T1 | alloc + cast + field write/read-back (struct, array) | values exact, both targets |
| T2 | alignment: alloc(1, 64), alloc(3, 16), misaligned-bump cases | returned addresses ≡ 0 mod align |
| T3 | `alloc(0, 8)`, `alloc(huge, 8)` overflow, `alloc(8, 8192)` | `null` each; arena still usable after |
| T4 | growth: allocations totaling > 64 KiB and one > 64 KiB single request | all valid simultaneously; earlier data intact |
| T5 | `free(p)` then read `*p`; double `free(p)`; `free(null)` | defined no-op: values intact (arena) |
| T6 | `arena_reset()` then fresh alloc reuses space; pre-reset pointer documented UB (not executed as pass/fail) | post-reset alloc works; old pointer listed UB |
| T7 | alloc failure injection (oversized request loop until null) | `null` returned, no trap, prior blocks intact |
| T8 | cross-target parity: same fixture program, exit code + stdout identical on x86-64 native and AArch64/qemu | parity |
| T9 | stack/static strays: `&local` escape and literal-write documented UB | documented, not asserted |

## 8. Deferred decisions [DECIDED deferrals — HYD-DEC-011]

1. General-purpose heap allocator (individual reclaim) — post-v0.1.0
   experiment; `free` semantics would change per §4.2, a breaking,
   decision-logged change.
2. Function-pointer representation/calling (needed by custom allocator
   interfaces) — DEFERRED with function types (`TYPE_SYSTEM.md` §7).
3. Zero-initialization helpers, `realloc` — DEFERRED to `std.mem` (M8).
