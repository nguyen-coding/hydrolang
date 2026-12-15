# Hydrolang — Data Layout Specification (Session 01.2)

- **Purpose:** normative binary layout of every compiler-internal structure,
  so independent Assembly modules (lexer, parser, semantic, IR, backends,
  driver) agree byte-for-byte on field offsets without guessing.
- **Scope:** compiler-internal structures only. Layout of *generated-program*
  types (primitives, structs, arrays) is `TYPE_SYSTEM.md` §2–§3 and is
  unchanged by this document.
- **Status:** SPECIFIED (HYD-DEC-015; `SourceFile.line_count` per HYD-DEC-021,
  Session 01.3). Nothing is IMPLEMENTED or VERIFIED;
  golden layout tests are defined in §9 and run from M1 onward.
- **Verification:** offset/size assertions in M1–M4 test suites
  (`TESTING_STRATEGY.md`); each structure below names its test.

Session 01.1 published two sizes without derivations (Token "24 B", AST Node
"48 B" in `ARCHITECTURE.md` §9). Both derivations were wrong (see §10). This
document replaces them with calculated layouts. Any future layout change is
a decision-log amendment **before** code changes (`CONTRIBUTING.md` rule 1).

## 1. Global layout conventions [DECIDED — HYD-DEC-015]

1. **Word model:** LP64 on both compiler-host and generated-program targets:
   pointer = 8 bytes, `usize`/`isize`/`i64`/`u64`/`f64` = 8, `i32`/`u32`/`f32` = 4,
   `i16`/`u16` = 2, `i8`/`u8`/`bool`/`char` = 1.
2. **Alignment:** a scalar's alignment equals its size (8/4/2/1). A composite
   structure's alignment is the maximum alignment of its fields — **not** its
   size. (E.g. `SourceLoc` is 16 bytes with alignment 4; see §3.)
3. **Field order:** fields are declared in the order listed in each table;
   offsets are assigned sequentially, inserting the minimum padding needed
   to meet each field's alignment. Structure size is rounded up to a
   multiple of its alignment. This is the same rule as generated-program
   structs (`TYPE_SYSTEM.md` §3.3), applied to compiler structures.
4. **Padding:** padding bytes have unspecified contents and must never be
   read. Arena memory is uninitialized; every field must be written before
   it is read. Reserved/pad fields listed in tables must be written as 0.
5. **Endianness:** little-endian on both targets (`ABI.md` §4). Multi-byte
   fields are stored least-significant byte first. Pointer values are stored
   as the raw target address.
6. **Arrays:** elements are contiguous with stride = element size (already a
   multiple of element alignment, so no per-element padding exists).
7. **Function pointers:** DEFERRED in v0.1.0 (`TYPE_SYSTEM.md` §7). No
   structure in this document contains a function pointer. If function types
   are ever specified, their representation (code pointer, 8 bytes,
   alignment 8, on both targets) requires a new decision-log entry first.
8. **Host restriction:** the compiler (`hydro`) itself is built only for
   LP64 hosts (x86-64 Linux first; AArch64 Linux when its host support lands).
   32-bit hosts are unsupported in v0.1.0.

### 1.1 Why layouts are identical on x86-64 and AArch64

Every field type used below is an integer of width 1/2/4/8, a pointer, or a
nested structure of those. On both LP64 Linux targets: pointer size/alignment
= 8/8, integer size/alignment = width/width, endianness = little. Therefore
the offset calculation in rule 3 yields identical results for both hosts.
There is **no** target-specific layout difference in this document; if a
future field breaks this (e.g. a field whose alignment differs by target),
a per-target table is required by amendment.

## 2. Conventions for the field tables

Each table gives: offset, field name, type (`u8/u16/u32/u64/i8…/i32/i64`,
`*T` = pointer, or a nested structure name), size, alignment, purpose.
"Validity" states when the field may be read and what values are legal.
Unsigned fields of width < 8 holding counts/indices are unsigned unless
named as signed registers (`dst`, `src1`, `src2`, vreg ids), which use
`i32` with `-1` = "absent" (see `HYDRO_IR.md` §4).

## 3. SourceLoc (16 bytes, alignment 4)

| Offset | Field | Type | Size | Align | Purpose / validity |
|---:|---|---|---:|---:|---|
| 0 | `file_id` | u32 | 4 | 4 | Index into the driver's source-file table. Validity requires the id to name a loaded `SourceFile` (§4). |
| 4 | `line` | u32 | 4 | 4 | **1-based** line number (first line = 1). `0` is reserved for "no location" (synthetic nodes) and must never appear in a diagnostic. |
| 8 | `col` | u32 | 4 | 4 | **1-based** column in Unicode scalar values (code points) from line start. Tab counts as 1 column. `0` only with `line = 0`. |
| 12 | `byte_offset` | u32 | 4 | 4 | **0-based** byte offset from start of file (first byte = 0). |

- **Size calculation:** 4+4+4+4 = 16; no padding (all fields align 4);
  alignment 4; size 16 is already a multiple of 4. **Total: 16 bytes.**
- **UTF-8:** the lexer validates the whole file as well-formed UTF-8
  (RFC 3629 rules: no overlong forms, no surrogates U+D800–U+DFFF, nothing
  above U+10FFFF) before tokenizing; the first invalid byte is a lexical
  error located by counting to that byte. `col` counts scalar values, so a
  tab is 1 column and a multi-byte character inside a string/comment is
  1 column. `byte_offset` always counts bytes.
- **CRLF:** a `\r\n` pair is one newline; it advances `line` by 1 and resets
  `col` to 1. A lone `\r` is skipped whitespace and counts as 1 column.
- **Limits/overflow:** `byte_offset` is u32, so a source file may be at most
  4,294,967,295 bytes (2^32−1); larger files are a driver error
  ("source file too large") before lexing. `line`/`col` overflow (more than
  2^32−1 lines/columns) is likewise a lexical error, not a wrap.
- **Ownership:** stored by value inside `Token`, AST `Node`, `IRFunction`,
  `Diagnostic`. No ownership.

## 4. SourceFile (56 bytes, alignment 8)

| Offset | Field | Type | Size | Align | Purpose / validity |
|---:|---|---|---:|---:|---|
| 0 | `id` | u32 | 4 | 4 | File id used by `SourceLoc.file_id`. Unique per compilation. |
| 4 | `line_count` | u32 | 4 | 4 | Number of lines. `line_starts` has `line_count + 1` valid elements (last is the `len` sentinel). Stored explicitly (HYD-DEC-021) because a trailing empty line's start equals `len` and is indistinguishable from the sentinel by scanning. |
| 8 | `buf` | `*u8` | 8 | 8 | Owned copy of the file bytes (driver arena). Never modified after load. |
| 16 | `len` | u64 | 8 | 8 | Byte length of `buf` (0 for an empty file; `buf` may then be null). |
| 24 | `line_starts` | `*u32` array | 8 | 8 | Owned array; element *k* is the byte offset of line *k+1* start. Length = `line_count + 1` with a sentinel element equal to `len`. |
| 32 | `line_cap` | u64 | 8 | 8 | Capacity (elements) of `line_starts`. |
| 40 | `path` | `*u8` | 8 | 8 | Owned, NUL-terminated path string as given (copy). |
| 48 | `path_len` | u64 | 8 | 8 | Length of `path` excluding the NUL. |

- **Size:** offsets 0,8,16,24,32,40,48; last field ends at 56; alignment 8;
  56 is a multiple of 8. **Total: 56 bytes.**
- **Invariants:** `line_starts[0] = 0` when `len > 0`; elements
  `0..line_count` are strictly increasing, except that a final empty line
  (file ending in a newline) has start == `len`, equal to the sentinel —
  `line_count` (offset 4) is authoritative, never derive it by scanning
  for the sentinel. `line_starts[line_count] = len` (sentinel). Empty file:
  `line_count = 0`, `line_starts[0] = 0 = len` (sentinel only). A file not
  ending in a newline has its last line's start < `len`.
- **Ownership/lifetime:** driver arena; alive for the whole compilation.
  Token text and AST/IR nodes reference these bytes (see §5–§6).

## 5. Token (32 bytes, alignment 8) — supersedes the Session 01.1 "24 B" claim

| Offset | Field | Type | Size | Align | Purpose / validity |
|---:|---|---|---:|---:|---|
| 0 | `kind` | u32 | 4 | 4 | Token kind enum (§5.1). Always valid after lexing. |
| 4 | `text_len` | u32 | 4 | 4 | Length in **bytes** of the token's source text. May be 0 only for the synthetic EOF token. |
| 8 | `text_ptr` | `*u8` | 8 | 8 | Points into the owning `SourceFile.buf` at `loc.byte_offset`. **Borrowed**, never owned. Null only for synthetic EOF. |
| 16 | `loc` | `SourceLoc` | 16 | 4 | Location of the token's first byte. For NEWLINE, the `\n` (or `\r` of `\r\n`). |

- **Size calculation:** `kind` 0–3, `text_len` 4–7, `text_ptr` at 8–15
  (already 8-aligned, no padding), `loc` 16–31. Alignment 8 (from
  `text_ptr`); 32 is a multiple of 8. **Total: 32 bytes.** (The Session 01.1
  field order `kind, text_ptr, text_len, loc` would place `loc` at offset 24
  and end at 40 bytes — its "24 B" figure matched no packing of its own
  fields; see §10.)
- **Ownership:** the `Token` object lives in the lexer arena; `text_ptr`
  borrows `SourceFile.buf`. Valid for the whole compilation. Literal values
  (int/float/char/string contents) are **decoded from the text slice** by
  the parser/semantic phase; the lexer stores no decoded value. String
  literal escape-decoded bytes are materialized later and interned (§6.5).
- **Validity:** `text_ptr + text_len ≤ buf + len` always. Keywords and type
  names lex as `TK_IDENT` with their text; the parser decides (`GRAMMAR.md` §1).

### 5.1 Token kind enum values (normative assignment)

Values are frozen; new kinds are appended by amendment only.

| Value | Kind | Value | Kind |
|---:|---|---:|---|
| 0 | `TK_EOF` | 24 | `TK_STAR` (`*`) |
| 1 | `TK_NEWLINE` | 25 | `TK_SLASH` (`/`) |
| 2 | `TK_IDENT` | 26 | `TK_PERCENT` (`%`) |
| 3 | `TK_INT_LIT` | 27 | `TK_EQEQ` (`==`) |
| 4 | `TK_FLOAT_LIT` | 28 | `TK_NEQ` (`!=`) |
| 5 | `TK_CHAR_LIT` | 29 | `TK_LT` (`<`) |
| 6 | `TK_STRING_LIT` | 30 | `TK_LE` (`<=`) |
| 7 | `TK_FN` | 31 | `TK_GT` (`>`) |
| 8 | `TK_LET` | 32 | `TK_GE` (`>=`) |
| 9 | `TK_VAR` | 33 | `TK_ANDAND` (`&&`) |
| 10 | `TK_STRUCT` | 34 | `TK_OROR` (`||`) |
| 11 | `TK_IF` | 35 | `TK_BANG` (`!`) |
| 12 | `TK_ELSE` | 36 | `TK_ASSIGN` (`=`) |
| 13 | `TK_WHILE` | 37 | `TK_ARROW` (`->`) |
| 14 | `TK_RETURN` | 38 | `TK_COLON` (`:`) |
| 15 | `TK_IMPORT` | 39 | `TK_SEMI` (`;`) |
| 16 | `TK_PUB` | 40 | `TK_COMMA` (`,`) |
| 17 | `TK_CAST` | 41 | `TK_LPAREN` (`(`) |
| 18 | `TK_TRUE` | 42 | `TK_RPAREN` (`)`) |
| 19 | `TK_FALSE` | 43 | `TK_LBRACE` (`{`) |
| 20 | `TK_NULL` | 44 | `TK_RBRACE` (`}`) |
| 21 | `TK_PLUS` (`+`) | 45 | `TK_LBRACKET` (`[`) |
| 22 | `TK_MINUS` (`-`) | 46 | `TK_RBRACKET` (`]`) |
| 23 | `TK_DOT` (`.`) | 47 | `TK_AMP` (`&`) |

## 6. AST Node (64 bytes, alignment 8) — supersedes the Session 01.1 "48 B" claim

### 6.1 Chosen representation

One fixed-size node for all constructs, as a **linked tree**: each node has
a `first_child` pointer and a `next_sibling` pointer; a node's children form
a singly-linked list in source order, terminated by null. This replaces the
Session 01.1 `child0..child2` fixed triple, which (a) was arithmetically
inconsistent with 48 bytes (§10) and (b) cannot represent argument lists,
parameter lists, statement lists, or struct-field lists of arbitrary length.
A fixed 64-byte size is chosen deliberately over variable-size tagged
unions because: the compiler arena is a bump allocator (one size class,
`hydro_ast_alloc()` is a single bump), AST-dump goldens are simpler, and
field access never needs a kind-based offset adjustment in Assembly.
The cost (memory) is measured per `BENCHMARK_STRATEGY.md`; changing this
node requires a decision-log amendment with benchmark evidence.

| Offset | Field | Type | Size | Align | Purpose / validity |
|---:|---|---|---:|---:|---|
| 0 | `kind` | u32 | 4 | 4 | Node kind enum (§6.2). |
| 4 | `flags` | u32 | 4 | 4 | Per-kind flags (§6.3). Parser-written; semantic may add bits. |
| 8 | `loc` | `SourceLoc` | 16 | 4 | Location of the node's first token. |
| 24 | `type_id` | u32 | 4 | 4 | Result type after semantic checking. `0` = NONE (unchecked); parser writes 0; semantic fills every expression node. Type ids per `HYDRO_IR.md` §2. |
| 28 | `aux` | u32 | 4 | 4 | Per-kind code: operator enum for `BinOp`/`UnaryOp` (§6.4), primitive type code for `TypePrim` (equals its type id). 0 where unused. |
| 32 | `first_child` | `*Node` | 8 | 8 | Head of child list in source order; null if leaf. |
| 40 | `next_sibling` | `*Node` | 8 | 8 | Next node in the parent's child list; null at end. |
| 48 | `str_id` | u32 | 4 | 4 | Interned-string id (§6.5) for names. `0` = none. |
| 52 | `reserved` | u32 | 4 | 4 | Must be 0. |
| 56 | `imm` | i64 | 8 | 8 | Literal payload: integer value, float IEEE bits, char byte in bits 0–7, bool 0/1, array length for `TypeArray`. 0 for non-literals. |

- **Size calculation:** 0–3 kind, 4–7 flags, 8–23 loc, 24–27 type_id,
  28–31 aux, 32–39 first_child, 40–47 next_sibling, 48–51 str_id,
  52–55 reserved, 56–63 imm. No padding inserted (every field already at its
  natural alignment). Alignment 8; 64 is a multiple of 8. **Total: 64 bytes.**

### 6.2 Node kind enum (normative assignment)

| Value | Kind | Children (in order) | Payload |
|---:|---|---|---|
| 1 | `ND_MODULE` | imports then declarations, source order | — |
| 2 | `ND_IMPORT` | one `ND_IDENT` per path segment | `str_id` = alias (copy of last segment's id) |
| 3 | `ND_FUNCTION` | params (`ND_PARAM`…), then body `ND_BLOCK` | `str_id` = name; flags bit0 = pub |
| 4 | `ND_PARAM` | one type node | `str_id` = name |
| 5 | `ND_STRUCT_DECL` | one `ND_FIELD_DECL` per field | `str_id` = name; flags bit0 = pub |
| 6 | `ND_FIELD_DECL` | one type node | `str_id` = field name |
| 7 | `ND_CONST_DECL` | type node, initializer expr | `str_id` = name; flags bit0 = pub |
| 8 | `ND_BLOCK` | statements in order | — |
| 9 | `ND_LET_STMT` | type node or none, initializer expr | `str_id` = name |
| 10 | `ND_VAR_STMT` | type node or none, initializer expr | `str_id` = name |
| 11 | `ND_ASSIGN_STMT` | target expr, value expr | — |
| 12 | `ND_RETURN_STMT` | value expr or none | — |
| 13 | `ND_IF_STMT` | cond, then-block, else-block or else-if stmt | — |
| 14 | `ND_WHILE_STMT` | cond, body block | — |
| 15 | `ND_EXPR_STMT` | expr | — |
| 16 | `ND_BINOP` | left, right | `aux` = operator (§6.4) |
| 17 | `ND_UNARYOP` | operand | `aux` = operator (deref/address-of here) |
| 18 | `ND_CAST` | type node, operand expr | — |
| 19 | `ND_CALL` | callee expr, then arg exprs | — |
| 20 | `ND_INDEX` | base expr, index expr | — |
| 21 | `ND_FIELD_ACCESS` | base expr | `str_id` = field/member name |
| 22 | `ND_INT_LIT` | — | `imm` = value |
| 23 | `ND_FLOAT_LIT` | — | `imm` = IEEE bits |
| 24 | `ND_CHAR_LIT` | — | `imm` bits 0–7 = byte |
| 25 | `ND_STRING_LIT` | — | `str_id` → interned decoded bytes (§6.5) |
| 26 | `ND_BOOL_LIT` | — | `imm` 0/1 |
| 27 | `ND_NULL_LIT` | — | — |
| 28 | `ND_IDENT` | — | `str_id` = name |
| 29 | `ND_STRUCT_LIT` | one `ND_FIELD_INIT` per field | `str_id` = struct type name |
| 30 | `ND_FIELD_INIT` | value expr | `str_id` = field name |
| 31 | `ND_TYPE_PRIM` | — | `aux` = primitive code (= type id, `HYDRO_IR.md` §2) |
| 32 | `ND_TYPE_NAMED` | — | `str_id` = struct type name |
| 33 | `ND_TYPE_PTR` | pointee type node | — |
| 34 | `ND_TYPE_ARRAY` | element type node | `imm` = length N (N ≥ 1, semantic-checked) |
| 0 | — | kind 0 is invalid and must never be stored | |

Parenthesized expressions produce **no node**; the inner node is used
directly (its `loc` remains the inner expression's location).

### 6.3 Flags (per-kind defined bits; all other bits must be 0)

| Bit | Kinds | Meaning |
|---|---|---|
| 0 (value 1) | `ND_FUNCTION`, `ND_STRUCT_DECL`, `ND_CONST_DECL` | `pub` (exported) |

### 6.4 Operator codes for `aux` (BinOp/UnaryOp)

`OP_ADD=1 OP_SUB=2 OP_MUL=3 OP_DIV=4 OP_MOD=5 OP_EQ=6 OP_NE=7 OP_LT=8
OP_LE=9 OP_GT=10 OP_GE=11 OP_AND=12 OP_OR=13` (binary);
`OP_NEG=20 OP_NOT=21 OP_DEREF=22 OP_ADDR=23` (unary).
Mapping to IR opcodes is `HYDRO_IR.md` §4.

### 6.5 String interning

All identifier/field/type names and all decoded string-literal byte
sequences (with length) are interned in the lexer arena behind `str_id`
(u32, 0 = none/uninterned). The intern table itself is **frontend-private**
(lexer+parser are one component): its element layout is an abstract
interface (§7.10) because no other component reads it — downstream
components receive resolved names/bytes through semantic/IR structures.
Interning guarantees equal byte strings share one `str_id` within a
compilation, so name equality is an integer compare. String literal content
for `ND_STRING_LIT` is the escape-decoded byte sequence; its length is
obtained from the intern entry. Interned strings are never freed
individually.

### 6.6 Example memory representation

For the BinOp node of `a + b` in `return a + b` (file 0, line 2, col 12),
semantic-checked (`a`,`b` : i32, type_id 6 = I32):

| Offset | Bytes (little-endian) | Meaning |
|---:|---|---|
| 0 | `10 00 00 00` | kind 16 = ND_BINOP |
| 4 | `00 00 00 00` | flags 0 |
| 8 | `00 00 00 00` | loc.file_id 0 |
| 12 | `02 00 00 00` | loc.line 2 |
| 16 | `0C 00 00 00` | loc.col 12 (the `a`) |
| 20 | byte_offset (u32) | offset of `a` |
| 24 | `06 00 00 00` | type_id 6 (I32) |
| 28 | `01 00 00 00` | aux 1 = OP_ADD |
| 32 | ptr → ND_IDENT(a) | first_child |
| 40 | null | next_sibling (last child of Return) |
| 48 | `00 00 00 00` | str_id 0 (name lives on the child) |
| 52 | `00 00 00 00` | reserved |
| 56 | `00×8` | imm 0 |

### 6.7 Ownership and lifetime

Nodes are allocated only by the parser from the AST arena; never freed
individually, never shared between two parents (each node has exactly one
parent except `ND_MODULE`). Semantic checking mutates nodes in place
(fills `type_id`, may set flags). IR lowering reads but never mutates AST.
Alive until process exit.

## 7. Other normative structures

### 7.1 LexerState (48 bytes, alignment 8)

`TokenStream` in earlier documents is this structure, accessed through
`hydro_lexer_next(state*) -> Token*` and `hydro_lexer_peek(state, k)`:

| Offset | Field | Type | Size | Purpose / validity |
|---:|---|---|---:|---|
| 0 | `file` | `*SourceFile` | 8 | Borrowed; owned by driver. |
| 8 | `pos` | u64 | 8 | Next unscanned byte offset in `file.buf`; `pos ≤ file.len`. |
| 16 | `line` | u32 | 4 | 1-based line of `pos`. |
| 20 | `col` | u32 | 4 | 1-based scalar column of `pos`. |
| 24 | `bracket_depth` | u32 | 4 | `(`/`[` nesting depth ≥ 0; drives NEWLINE suppression (`GRAMMAR.md` §1). Braces not counted. |
| 28 | `la_count` | u32 | 4 | Buffered lookahead tokens (0..2). |
| 32 | `la0` | `*Token` | 8 | Lookahead token 0 (next token) when `la_count ≥ 1`. |
| 40 | `la1` | `*Token` | 8 | Lookahead token 1 when `la_count = 2`. |

Size: fields end at 48; alignment 8; **48 bytes**. The parser is the only
consumer besides the lexer; lookahead is at most 2 tokens (`GRAMMAR.md` §7).
Tokens returned are lexer-arena allocations (§5).

### 7.2 AST Module — abstract, via `ND_MODULE`

There is no separate `ASTModule`/`ASTFunction`/`ASTExpression` structure.
The module root is an `ND_MODULE` node (§6.2) whose child list is the
imports/declarations. Functions are `ND_FUNCTION` nodes, expressions are
the expression kinds of §6.2. **This is the explicit abstract-interface
decision required by Session 01.2 §5.5:** separate per-category structs
would duplicate the linked-tree representation and are not used. Any
component needing "the AST" receives `*Node` to `ND_MODULE`.

### 7.3 Symbol (56 bytes, alignment 8)

| Offset | Field | Type | Size | Purpose / validity |
|---:|---|---|---:|---|
| 0 | `name_id` | u32 | 4 | Interned name (§6.5). |
| 4 | `kind` | u32 | 4 | `SYM_FN=1 SYM_LET=2 SYM_VAR=3 SYM_CONST=4 SYM_PARAM=5 SYM_STRUCT=6 SYM_FIELD=7 SYM_IMPORT=8 SYM_BUILTIN=9`. |
| 8 | `type_id` | u32 | 4 | Variables/params/fields/consts: value type. Structs: STRUCT type id. Functions: return type (parameter types live on the `ND_FUNCTION` node). 0 = unresolved. |
| 12 | `module_id` | u32 | 4 | Defining module (index in driver load order). |
| 16 | `flags` | u32 | 4 | bit0 pub; bit1 defined; bit2 builtin. |
| 20 | `reserved` | u32 | 4 | 0. |
| 24 | `defining_node` | `*Node` | 8 | AST node that defined this symbol; null for builtins. |
| 32 | `scope_id` | u32 | 4 | Id of owning `Scope` (§7.4). |
| 36 | `reserved2` | u32 | 4 | 0. |
| 40 | `next_hash` | `*Symbol` | 8 | Hash-bucket chain (semantic-private table; capacity decided at M3 and recorded by amendment — capacity is an implementation parameter, not a layout). |
| 48 | `next_scope` | `*Symbol` | 8 | Chain of symbols declared in the same scope. |

Size: ends at 56, alignment 8, **56 bytes**.

### 7.4 Scope (32 bytes, alignment 8)

| Offset | Field | Type | Size | Purpose |
|---:|---|---|---:|---|
| 0 | `parent` | `*Scope` | 8 | Enclosing scope; null only for the root (program) scope. |
| 8 | `first_symbol` | `*Symbol` | 8 | Head of `next_scope` chain. |
| 16 | `depth` | u32 | 4 | Nesting depth (root = 0). |
| 20 | `scope_id` | u32 | 4 | Unique id (matches `Symbol.scope_id`). |
| 24 | `kind` | u32 | 4 | `SCOPE_ROOT=0 SCOPE_MODULE=1 SCOPE_FUNCTION=2 SCOPE_BLOCK=3`. |
| 28 | `module_id` | u32 | 4 | Module this scope belongs to. |

Size 32, alignment 8. Scopes are allocated in the semantic arena; lookup
walks `parent` chains.

### 7.5 TypeDesc — interned type table entry (48 bytes, alignment 8)

Type ids: `0`=NONE, `1..15` primitives in the fixed order of `HYDRO_IR.md`
§2, `≥16` compound types interned here. Structurally identical compound
types share one id (interning).

| Offset | Field | Type | Size | Purpose / validity |
|---:|---|---|---:|---|
| 0 | `tag` | u32 | 4 | `TY_PRIM=1 TY_PTR=2 TY_ARRAY=3 TY_STRUCT=4`. |
| 4 | `elem_type` | u32 | 4 | PTR: pointee type id. ARRAY: element type id. Else 0. |
| 8 | `struct_id` | u32 | 4 | STRUCT only: index into struct table (§7.6); else 0. |
| 12 | `prim_code` | u32 | 4 | PRIM only: 1..15 (equals the type id); else 0. |
| 16 | `size` | u64 | 8 | Byte size. VOID: 0. Pointer: 8. Array: `len × elem.size`. |
| 24 | `align` | u64 | 8 | Byte alignment. VOID: 0 (never allocated). |
| 32 | `len` | u64 | 8 | ARRAY only: element count (≥1); else 0. |
| 40 | `hash_next` | `*TypeDesc` | 8 | Interning hash chain (semantic-owned). |

Size 48, alignment 8. Entries for ids 1..15 (primitives) are pre-interned at
semantic start with sizes/alignments from `TYPE_SYSTEM.md` §2.

### 7.6 StructDesc (48 bytes, alignment 8) and StructField (32 bytes, alignment 8)

StructDesc:

| Offset | Field | Type | Size | Purpose |
|---:|---|---|---:|---|
| 0 | `name_id` | u32 | 4 | Interned struct name. |
| 4 | `field_count` | u32 | 4 | Number of fields (≥1; empty struct is a semantic error, `GRAMMAR.md` §2). |
| 8 | `size` | u64 | 8 | Total size, rounded up to `align` (`TYPE_SYSTEM.md` §3.3). |
| 16 | `align` | u64 | 8 | Max field alignment. |
| 24 | `fields` | `*StructField` array | 8 | Contiguous array of `field_count` entries, declaration order. Owned semantic arena. |
| 32 | `defining_node` | `*Node` | 8 | The `ND_STRUCT_DECL`. |
| 40 | `module_id` | u32 | 4 | Defining module. |
| 44 | `reserved` | u32 | 4 | 0. |

StructField (one array element):

| Offset | Field | Type | Size | Purpose |
|---:|---|---|---:|---|
| 0 | `name_id` | u32 | 4 | Field name. |
| 4 | `type_id` | u32 | 4 | Field type. |
| 8 | `offset` | i64 | 8 | Byte offset from struct base. |
| 16 | `size` | u64 | 8 | Field type size (cached). |
| 24 | `align` | u64 | 8 | Field type alignment (cached). |

StructDesc 48 B / alignment 8; StructField 32 B / alignment 8. Layout
computation (offsets/size/align) happens once in semantic analysis and is
shared verbatim by IR and both backends (`HYDRO_IR.md` §2).

### 7.7 IR structures — summary (normative detail in `HYDRO_IR.md` §3)

`Instr` 32 B, `BasicBlock` 64 B, `IRFunction` 64 B, `IRModule` 64 B,
`StaticDesc` 48 B, `CallArgs` header 16 B, param-array element 8 B.
Offsets are tabulated in `HYDRO_IR.md` §3. Virtual registers are **not** a
structure: a vreg is an `i32` index scoped to one function (`HYDRO_IR.md` §4).

### 7.8 Diagnostic (48 bytes, alignment 8)

| Offset | Field | Type | Size | Purpose |
|---:|---|---|---:|---|
| 0 | `file_id` | u32 | 4 | From `SourceLoc`. |
| 4 | `line` | u32 | 4 | 1-based; 0 only for driver-level errors without source (rendered without location). |
| 8 | `col` | u32 | 4 | 1-based. |
| 12 | `severity` | u32 | 4 | `DIAG_ERROR=1 DIAG_WARNING=2`. v0.1.0 stages emit errors only (first error aborts). |
| 16 | `code` | u32 | 4 | Stage-specific error code (defined per stage; 0 = generic). |
| 20 | `reserved` | u32 | 4 | 0. |
| 24 | `message` | `*u8` | 8 | Owned NUL-terminated message copy (driver arena). |
| 32 | `message_len` | u64 | 8 | Length excluding NUL. |
| 40 | `byte_offset` | u32 | 4 | From `SourceLoc`. |
| 44 | `reserved2` | u32 | 4 | 0. |

Size 48, alignment 8. Rendering format is `LANGUAGE_SPEC.md` §6.

### 7.9 BackendOutputBuffer (24 bytes, alignment 8)

| Offset | Field | Type | Size | Purpose |
|---:|---|---|---:|---|
| 0 | `buf` | `*u8` | 8 | Owned growable byte buffer (backend arena). |
| 8 | `len` | u64 | 8 | Bytes in use (assembly text; a terminating NUL is kept after `len` but not counted). |
| 16 | `cap` | u64 | 8 | Capacity in bytes. `len ≤ cap` invariant. |

Size 24, alignment 8. The driver writes `buf[0..len]` to the temporary `.s`
file; the buffer is then abandoned (arena discipline).

### 7.10 ParserState — abstract interface (frontend-private)

The parser (same component as lexer/AST, `compiler/frontend/`) keeps its
working state (current token pointer, token-source `LexerState*`, error
placeholder) in a structure whose layout is **private to the frontend
component**: it is never read by semantic/IR/backend modules, which receive
only `*Node`. It is therefore explicitly an abstract interface under
Session 01.2 §5.5: no fixed binary representation is required, but the
access discipline is normative — the parser reads tokens only via
`hydro_lexer_next`/`hydro_lexer_peek` (lookahead ≤ 2, §7.1), owns no token
memory, and allocates nodes only via the AST allocator. Same abstract
status applies to: the string-intern table (§6.5), the symbol-table hash
geometry (§7.3 capacity), and verifier-internal bitsets (`HYDRO_IR.md` §5).

## 8. Layout invariants (all structures)

1. Every pointer field is either null (where the table permits) or points
   to a correctly aligned object of the stated type in its owning arena.
2. Arena allocations return storage aligned to the structure's alignment.
3. Reserved/pad fields are 0 after construction (tests may assert this).
4. No structure contains a pointer to the middle of another structure
   (except by-design array elements `StructField[]`, param arrays — reached
   only via the stated base pointer + index).
5. Sizes above are **frozen for v0.1.0**; changing any field order, width,
   or total requires a decision-log amendment and golden updates together.

## 9. Verification examples / required checks

Offset-assertion fixtures (run at M1–M4, recorded per `TESTING_STRATEGY.md`):

1. `SourceLoc` size 16 align 4 with `byte_offset` at 12; `Token` 32/8 with
   `loc` at 16; `Node` 64/8 with `imm` at 56; `Instr` 32/8 with `imm` at 24;
   `BasicBlock` 64/8 with `next_block` at 48; `IRFunction` 64/8 with `loc`
   at 48; each asserted by a host test whose expected constants are derived
   from these tables, compared byte-for-byte.
2. Token text-slice invariant: for every fixture token,
   `buf + loc.byte_offset == text_ptr` and the slice equals the expected text.
3. AST example of §6.6 reproduced by a dump fixture (M2 goldens).
4. Cross-target: identical assertions pass on the x86-64 host build and the
   AArch64 host build (§1.1), proving host-independence.

## 10. What was wrong in Session 01.1 (correction record)

| Claim (01.1) | Correct calculation | Disposition |
|---|---|---|
| Token "24 B": `{kind:u32, text_ptr, text_len, loc}` | field order as written ⇒ `loc` at 24, end 40. No packing of those fields yields 24 (loc alone is 16). | Replaced by §5: reordered fields, **32 B**, proven. |
| AST Node "48 B": `{kind:u32, loc, child0..2, name_ptr, type_hint, imm:i64}` | as written ⇒ fields end at ≥72 (80 if `type_hint` is a pointer). Also 3 fixed children cannot hold arbitrary lists. | Replaced by §6: linked-tree node, **64 B**, proven; HYD-DEC-015. |
| `Instr` 24 B (`HYDRO_IR.md` §3) | arithmetic was correct, but `type_tag:u8` cannot hold compound type ids and CALL args had no defined storage. | Superseded by 32 B `Instr` in `HYDRO_IR.md` §3–§4 (HYD-DEC-017). |
| `BasicBlock`/`IRFunction`/`IRModule` field lists without offsets/counts | unimplementable as written (missing counts, duplicate terminator storage, unspecified arrays). | Fully specified in `HYDRO_IR.md` §3. |
| `SourceLoc` 16 B (`ARCHITECTURE.md` §4) | 4×u32 = 16, align 4. | **Correct — retained** (§3 above). |

## 11. Unresolved layout decisions

None for v0.1.0 structures. Explicitly deferred (not unresolved — decided
against): function-pointer representation (§1 rule 7), symbol-hash capacity
and intern-table geometry (§7.10, implementation parameters recorded at
their milestones), 32-bit hosts (§1 rule 8).