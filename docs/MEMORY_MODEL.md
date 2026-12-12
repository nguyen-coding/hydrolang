# Hydrolang — Memory Model Specification

## 1. Principles [Approved]

- Explicit manual memory management. No garbage collector. No hidden heap
  allocations in generated code (no allocation unless the source performs
  an explicit allocation operation).
- Memory kinds: **stack** (automatic, function-scope), **static** (module
  scope / globals / literals, program lifetime), **heap** (explicit
  alloc/free through an allocator interface).
- Alignment of every type is defined in `TYPE_SYSTEM.md`; a pointer to `T`
  obtained soundly is aligned for `T`.

## 2. Pointers and validity [Proposed rules, to be validated by tests]

- A pointer value is one of: null (`null`, typed per context), pointer to a
  live object, one-past-the-end of an array object, or a dangling pointer
  (after its object is deallocated or its stack frame returns).
- **Dereferencing** null, dangling, misaligned, or out-of-object pointers is
  undefined behavior (UB). The compiler inserts no checks in v0.1.0.
- **Freeing** a pointer that is null is allowed only if the allocator
  contract says so (§4); freeing stack/static memory, a non-base pointer,
  or an already-freed pointer is UB.
- Pointer comparison: `<` etc. only meaningful within one array object;
  cross-object ordering is unspecified. Equality anywhere is defined.
- Provenance **[Unresolved]**: whether casts may manufacture pointers to
  unrelated objects (C-style) or provenance is tracked. v0.1.0 must pick one
  rule before the pointer backend milestone; until then treat cross-cast
  pointers as UB.

## 3. Lifetimes and ownership

- Stack objects live until the enclosing function returns. Taking the
  address of a stack object and letting it escape the function creates a
  dangling pointer on return — UB **[Proposed]** (no borrow checker in
  v0.1.0; ownership is by convention/documentation, not enforcement).
- Static objects live for the whole program.
- Heap objects live from allocation until explicit deallocation.
- **Ownership [Proposed convention]:** the component that allocates owns;
  ownership transfer is explicit in code/comments and function contracts
  (parameter names/docs). No move semantics, no destructors in v0.1.0.
- Leaks are permitted by the model (programmer error, not UB) but are a
  defect quality tools/tests should catch where feasible.

## 4. Allocators [Proposed interface]

```text
alloc(size: usize, align: usize) -> void*   // explicit; may return null on failure
free(ptr: void*) -> void                     // explicit; ptr must be a live heap base
```

- `alloc` returns memory aligned to at least `align` (power of two), or
  `null` on failure — it never traps. Callers must check for `null` before
  dereferencing (dereferencing the null result is UB per §2).
- The default allocator implementation and its mechanism (brk/mmap bump
  arena vs free-list) is **[Unresolved]** — decide at the runtime milestone.
  A bump/arena allocator is the leading candidate for v0.1.0 simplicity and
  tiny runtime size; per-object `free` then becomes a no-op/reclamation
  note (**[Proposed]**, must be recorded as an ADR when chosen).
- Custom allocator interfaces (vtable/struct-of-function-pointers) are
  **[Future]** beyond a single default allocator.
- Dynamic arrays/strings that grow must call `alloc`/`free` explicitly in
  source — the language provides no hidden growth.

## 5. Strings

String literals are static read-only byte arrays with a compile-time-known
length **[Proposed v0.1.0]**. No implicit heap-allocated strings; building a
string dynamically requires explicit allocation by the programmer.
Modifying a literal is UB.

## 6. Compiler-internal memory (implementation note)

The compiler itself (written in Assembly) uses the same discipline: front-end
data structures (tokens, AST, IR) are allocated from a compiler arena that is
released wholesale (process exit or explicit reset), never per-node freed in
v0.1.0 **[Proposed]**. See `ARCHITECTURE.md` §5.

## 7. Unresolved decisions (must close before their milestones)

1. Pointer provenance through casts (§2).
2. Default allocator mechanism and `free` semantics (§4).
3. Whether `alloc` failure is null-return (proposed) vs trap.
4. Function-pointer representation and calling (needed by allocator
   interfaces and callbacks) — type syntax **[Unresolved]**, v0.1.0 may
   defer pointers-to-functions to [Future] if scope requires.
