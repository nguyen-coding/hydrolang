# Hydrolang — Grammar (EBNF, v0.1.0 — revised Session 01.2)

- **Purpose:** the complete, deterministic syntax of Hydrolang v0.1.0,
  implementable by hand-written recursive descent in Assembly.
- **Scope:** lexical rules, EBNF, statement termination, operator table,
  parser compatibility, valid/invalid examples.
- **Status:** FROZEN for v0.1.0 by HYD-DEC-004 as amended by HYD-DEC-016
  (Session 01.2 repairs: left-recursion removal, lexer-applied newline
  suppression, cast postfix fix, assignable-expression rule, struct-literal
  condition suppression, reserved primitive type names). Changing this
  grammar requires a new decision-log entry and updating lexer/parser
  tests together.
- **Verification:** grammar/lexer/parser test suites (`TESTING_STRATEGY.md`
  §2), M1/M2; not yet executed (no implementation exists).

Conventions: EBNF uses `{ x }` = zero-or-more, `[ x ]` = optional,
`|` = alternative, quoted strings = token text. Nonterminals in
`UPPER_SNAKE` are token kinds (`DATA_LAYOUT.md` §5.1). AST node targets are
`ND_*` kinds (`DATA_LAYOUT.md` §6.2).

## 1. Lexical rules [DECIDED — HYD-DEC-004/016]

### 1.1 Encoding and characters

- Source files are UTF-8. The lexer first validates the whole file as
  well-formed UTF-8 per RFC 3629 (no overlong encodings, no UTF-16
  surrogates U+D800–U+DFFF, no scalar above U+10FFFF); the first invalid
  byte is a lexical error at that byte's location (`DATA_LAYOUT.md` §3).
- Outside string/char literals and comments, only ASCII bytes are legal:
  any byte ≥ 0x80 there is a lexical error. Inside literals/comments,
  multi-byte sequences are permitted as validated above.
- A byte that matches no rule below is a lexical error:
  `error: unexpected character '<c>'` at its location. In particular a lone
  `|` is an error (only `||` exists) and a lone `@`, `#`, `$`, `?`, `~`, `^`,
  backslash outside a literal, or backtick is an error in v0.1.0.

### 1.2 Whitespace and newlines (lexer-level, normative)

- Space (0x20) and tab (0x09) are skipped. A lone CR (0x0D not followed by
  LF) is skipped whitespace. `CRLF` and lone `LF` are each one newline.
- **Newline suppression (lexer-applied — HYD-DEC-016):** the lexer emits a
  `TK_NEWLINE` token for a newline **unless** any of these holds, in which
  case the newline is skipped like whitespace (line/col still advance):
  1. the previous emitted significant token (comments/whitespace don't
     count) is one of: a binary operator (`+ - * / % == != < <= > >= && ||`),
     `=`, `->`, `:`, `,`, `.`, `(`, `[`, or keyword `import`, `if`, `while`,
     `else`;
  2. the next significant token (skipping whitespace, comments, and further
     newlines) is `.` or `[`;
  3. the lexer `bracket_depth` (`(`/`[` nesting, `DATA_LAYOUT.md` §7.1) is ≥ 1.
- Consequences, each directly testable at lexer level (§8):
  - `return\n42` — newline after `return` is **not** suppressed (`return` is
    not in list 1): `return` has no value; `42` on the next line is a
    separate statement (see §3.3).
  - `a +\n b` — suppressed by rule 1. `a\n+ b` — **not** suppressed (next
    token `+` is not `.`/`[`): the statement ends at `a`; `+ b` is a syntax
    error. A newline before a binary operator terminates the statement.
  - `a\n .b` / `a\n [i]` — suppressed by rule 2.
  - Newlines inside `( )` and `[ ]` (call args, index, parenthesized exprs,
    parameter lists) never emit `TK_NEWLINE` (rule 3).
  - Newlines inside `{ }` **do** emit (rule 3 counts only `(`/`[`), except
    where rules 1–2 apply. Inside struct literals the parser additionally
    skips `TK_NEWLINE`s (§7).
- Runs of newlines emit one `TK_NEWLINE` per newline, but the parser's
  `skip_terminators` collapses runs as empty statements (§3); `;` and
  NEWLINE are interchangeable terminators in statement position.

### 1.3 Comments

- `//` runs to (not including) the next newline or EOF. The terminating
  newline, if present, is processed normally (§1.2) — so `let x = 1 // hi`
  followed by newline still terminates the statement.
- `/* … */` ends at the **first** `*/` (not nested). Newlines inside a block
  comment advance line/col but emit **no** `TK_NEWLINE` (a comment is
  whitespace). An unterminated block comment is a lexical error reported at
  the comment's start location.
- `//` inside a string literal is text, not a comment (and vice versa).

### 1.4 Identifiers, keywords, reserved type names

- Identifier: `[A-Za-z_][A-Za-z0-9_]*` (ASCII only).
- Keywords (distinct token kinds, never usable as identifiers):
  `import pub fn let var struct if else while return true false cast null`.
- **Reserved primitive type names** (lex as `TK_IDENT`; reserved by parser
  rule — HYD-DEC-016): `void bool char i8 i16 i32 i64 u8 u16 u32 u64 f32 f64
  usize isize`. They may appear **only** where a type is parsed. Using one
  as a binding name or value identifier is a syntax error
  ("`i32` is a type name, not an identifier"). In expression position a
  reserved name is likewise a syntax error. (Session 01.1 listed these in
  the `primitive` production but omitted them from the keyword list, leaving
  `var i32: i32 = 3` ambiguous; this rule resolves it.)
- All other identifiers — including `and`, `or`, `not`, `as`, `for`, `break`,
  `continue` — are ordinary identifiers in v0.1.0. They have no operator or
  statement meaning. (Future-keyword repurposing risk is recorded in
  `SPECIFICATION_AUDIT.md` §5; adding those features requires reserving the
  names by decision then.)

### 1.5 Integer literals

- Decimal: `[0-9](_?[0-9])*` — leading zeros allowed and decimal (`0123` = 123).
- Hex: `0x[0-9a-fA-F](_?[0-9a-fA-F])*` (prefix lowercase `0x` only).
  Binary: `0b[01](_?[01])*` (prefix lowercase `0b` only).
- Underscore rule (all literal kinds): a single `_` may appear only between
  two digits. `_1`, `1_`, `1__2`, `0x_1` are lexical errors.
- No suffixes. A numeric literal immediately followed by a letter or
  underscore-starting identifier character (no separator) is a **lexical
  error** (`1i32`, `0xFFg` are lexical errors, not two tokens). This is
  also the `0b102` digit rule (§8 N19): any character that would extend
  or invalidate the literal but is not part of a valid literal makes the
  whole token a lexical error at the literal's start.
- The lexer's job is token text only; range checking is semantic
  (`TYPE_SYSTEM.md` §2 ladder). A decimal/hex/binary literal whose value
  exceeds u64 range is a semantic error (out of range), reported by the
  checker, not the lexer. Negative numbers are unary `-` applied to a
  literal (`-0x1`), never part of the literal token.

### 1.6 Float literals

- Form: `D+ "." D+ [eE]` or `D+ [eE]`, where `D+` = decimal digits with the
  §1.5 underscore rule, and exponent = `e`/`E`, optional `+`/`-`, then
  `D+`. A float must contain `.` or an exponent. Valid: `1.5`, `1.5e-3`,
  `2.0`, `1e5`, `1_000.5`. Invalid: `1.` (no digit after `.`), `.5` (leading
  `.` is `TK_DOT`), `1e` (no exponent digits), `1.5e2.5`.
- A malformed float (`1e`, `1.5e`, `1e+`) is a lexical error (the lexer
  commits to float scanning on seeing `.` after digits or `e`/`E`).
- Hex floats are not supported: `0x1.5` lexes as INT(`0x1`) DOT INT(`5`)
  and is rejected by the parser in expression position.
- Range/precision handling is semantic (`TYPE_SYSTEM.md` §2).

### 1.7 Char literals

- Form: `'`, one unit, `'`. A unit is one printable ASCII byte (0x20–0x7E)
  except `'` and `\`, or one escape: `\\ \' \n \r \t \0 \xHH` where `\xHH`
  is exactly two hex digits and `\0` is exactly backslash+`0` (value 0).
- Errors: empty `''`, multi-unit `'ab'`, unterminated `'a`, invalid escape
  `'\q'`, `\x` without two hex digits, and any non-ASCII unit (char is one
  byte, 0–255, in v0.1.0 — a multi-byte UTF-8 character here is an error).
- Type is `char` (`TYPE_SYSTEM.md` §2).

### 1.8 String literals

- Form: `"`, zero or more units, `"`. Units: printable ASCII except `"` and
  `\`, raw tab (0x09), any validated multi-byte UTF-8 sequence, or an escape
  as §1.7 plus `\"`. Raw control bytes other than tab (< 0x20, incl. raw
  newline) are lexical errors; a string may not span lines.
- The token text includes the quotes; escape decoding (to the byte sequence
  used for `ND_STRING_LIT` interning, `DATA_LAYOUT.md` §6.5) happens in the
  parser. Length means **decoded byte length** (escapes count once).
  `\0` embeds a NUL byte; lengths are explicit everywhere, never
  NUL-derived.

### 1.9 Operators and punctuation (maximal munch)

`->` `==` `!=` `<=` `>=` `&&` `||` `+` `-` `*` `/` `%` `<` `>` `!` `&` `=` `:`
`;` `,` `(` `)` `{` `}` `[` `]` `.`
Notes: `*` is multiply / dereference / pointer-type marker by parser context;
`&` is address-of only (no binary `&`, no `|`/`^`/`~` bitwise operators in
v0.1.0 — `a & b` is a syntax error); `/` starts a comment only as `//`/`/*`.

## 2. Grammar (EBNF, left-recursion-free)

```ebnf
module          = { import_decl | declaration } EOF
import_decl     = "import" ident_path terminator
ident_path      = IDENT { "." IDENT }

declaration     = [ "pub" ] ( function_decl | struct_decl | const_decl )
const_decl      = "let" IDENT ":" type "=" expr terminator
function_decl   = "fn" IDENT "(" [ params ] ")" [ "->" type ] block
params          = param { "," param }
param           = IDENT ":" type
struct_decl     = "struct" IDENT "{" { field_decl terminator } "}"
field_decl      = IDENT ":" type

type            = atomic_type { "*" }
atomic_type     = primitive_type | IDENT
                | "[" type ";" INT_LIT "]"
primitive_type  = "void" | "bool" | "char"
                | "i8" | "i16" | "i32" | "i64"
                | "u8" | "u16" | "u32" | "u64"
                | "f32" | "f64" | "usize" | "isize"

block           = "{" { statement } "}"
statement       = let_stmt | var_stmt | return_stmt
                | if_stmt | while_stmt | block
                | assign_or_expr_stmt
let_stmt        = "let" IDENT [ ":" type ] "=" expr terminator
var_stmt        = "var" IDENT [ ":" type ] "=" expr terminator
return_stmt     = "return" [ expr ] terminator
if_stmt         = "if" expr block [ "else" ( if_stmt | block ) ]
while_stmt      = "while" expr block
assign_or_expr_stmt
                = expr [ "=" expr ] terminator
                  (* "=" form only if expr is assignable, §4 *)
terminator      = NEWLINE | ";"

expr            = or_expr
or_expr         = and_expr { "||" and_expr }
and_expr        = equality_expr { "&&" equality_expr }
equality_expr   = relational_expr { ("==" | "!=") relational_expr }
relational_expr = additive_expr { ("<" | "<=" | ">" | ">=") additive_expr }
additive_expr   = multiplicative_expr { ("+" | "-") multiplicative_expr }
multiplicative_expr
                = unary_expr { ("*" | "/" | "%") unary_expr }
unary_expr      = ("-" | "!" | "*" | "&") unary_expr
                | postfix_expr
postfix_expr    = cast_or_primary { "." IDENT | "[" expr "]" | "(" [ args ] ")" }
cast_or_primary = "cast" "<" type ">" "(" expr ")" | primary
primary         = INT_LIT | FLOAT_LIT | CHAR_LIT | STRING_LIT
                | "true" | "false" | "null" | IDENT [ struct_literal_tail ]
                | "(" expr ")"
struct_literal_tail
                = "{" field_init { "," field_init } "}"
field_init      = IDENT ":" expr
args            = expr { "," expr }
```

Semantic (not grammatical) restrictions attached to productions — the
parser accepts, the checker rejects with a located error:
- `return` with/without value vs. declared return type (`TYPE_SYSTEM.md` §4).
- `assign_or_expr_stmt` with `=`: target must be assignable (§4).
- `const_decl` initializer must be a constant expression (§6).
- `[T; N]`: N ≥ 1 and `N × sizeof(T)` must not overflow (§6).
- `struct_decl`: at least one field; field names unique (§6).
- Struct literal: exactly the struct's fields, each once (§3.4).
- `void` as parameter/field/array-element type (§6); reserved-name misuse
  (§1.4) **is** grammatical (parser rejects).

### 2.1 What changed from Session 01.1 and why

| 01.1 production | Problem | 01.2 replacement |
|---|---|---|
| `type = type "*"` | direct left recursion; not RD-parseable | `type = atomic_type { "*" }` (append suffixes iteratively) |
| `lvalue = IDENT { "." IDENT \| "[" expr "]" \| "*" }` + separate `assign_stmt` | `*p = 1` unparseable (lvalue must start with IDENT); statement dispatch needs unbounded lookahead to choose assign vs expr | single `assign_or_expr_stmt`: parse full `expr`; if `=` follows, target must satisfy assignable predicate (§4) |
| `cast_expr` reached only via `unary`, result took no postfix suffixes | `cast<T>(x)[0]`, `cast<T>(x).f` unparseable | `postfix_expr` bases on `cast_or_primary`; suffixes apply to cast results |
| struct literal in `primary` usable everywhere | `while ready { … }` ambiguous (bool var vs struct literal) | condition-context suppression (§3.4) |
| `terminator = NEWLINE \| ";" \| <before "}"> \| <before EOF>` | informal; `}`/EOF cases unspecified | §3 gives exact rules; terminator optional only before `}` and at EOF |

## 3. Statement termination [DECIDED — HYD-DEC-004/016]

### 3.1 Terminators

A "terminator" is a `TK_NEWLINE` or `TK_SEMI` token. After a
terminator-requiring statement the parser accepts: one terminator; or,
where §3.2 allows, zero terminators. `skip_terminators` consumes any run
(≥0) of terminators (empty statements: extra `;`/blank lines are always
legal between statements and before `}`).

### 3.2 Exact cases

| Case | Rule |
|---|---|
| `let`/`var`/`return`/assign/expr statements | terminator required, **unless** the next token is `}` or EOF, in which case it is optional. |
| Multiple statements on one line | only with `;`: `a = 1; b = 2` valid; `a = 1 b = 2` invalid (§1.2: no newline, no `;`). |
| Empty statements | any run of `;`/NEWLINE between statements collapses (no error, no node). |
| Line continuation generally | only via §1.2 suppression rules; there is no trailing `\` mechanism. |
| Newlines in `( )` / `[ ]` | never terminators (§1.2 rule 3). |
| Newlines in `{ }` blocks | terminators (subject to §1.2 rules 1–2). |
| Newline before binary operator at depth 0 | terminator (§1.2): ends the statement; the operator starting the next line is a syntax error. |
| Newline after binary operator / `=` / `->` / `:` / `,` / `.` / keywords in §1.2 | suppressed (continuation). |
| Newline before `.` or `[` | suppressed (§1.2 rule 2): `a\n.b` is one expression. |
| Newline after `return` | terminator; `return` has no value (§3.3). |
| Newline after `else` | suppressed (§1.2 rule 1 lists `else`), but `else` must be followed by a block or `if`. |
| Newline between `}` and `else` | allowed: after an if-then block the parser skips terminators before testing for `else` (§7). `else` appearing after intervening statements is an error (`else` token unexpected). |
| Newline before `}` closing a block/struct/member list | allowed (empty terminators). Struct-decl fields: each field requires a terminator **except** a field immediately before `}` (§3.2 last row of block rule analog: `struct P { x: i32 }` valid, terminator optional). |
| Newline between `if`/`while` condition and `{` | **syntax error**: the newline is not suppressed (§1.2: prev token is the condition's last token, next is `{`), and `parse_if`/`parse_while` do not skip terminators before the block. Write the `{` on the condition's line. |
| Newline in a declaration header before `{` (after `fn f(…)`, after `struct S`, after `-> T`) | **syntax error** for the same reason (no suppression, no skip). Newlines inside the header's `( )` are fine (§1.2 rule 3); after `->`/`,`/`:` they are suppressed (rule 1). |
| EOF | terminates a final statement (including `import_decl`/`const_decl`) and the module; no terminator needed. |

### 3.3 `return` followed by newline

`return` newline `42` is `return` (no value) then an expression statement
`42`. In a `-> i32` function this is two semantic errors (missing return
value; unreachable code is **not** a distinct error in v0.1.0 — the
`return` type error suffices). In a `void` function, `return\n42` is valid
syntax (returns, then unreachable expression statement). Test fixtures
must use the exact forms in §8.

### 3.4 Struct literals in conditions

A struct literal may not be the unparenthesized **outermost** form of an
`if`/`while` condition, and (stronger, decidable) the parser parses
conditions with `struct_literals_enabled = false` throughout the condition
expression **except** that it is re-enabled inside: parenthesized
expressions `( … )`, call arguments, index brackets, and cast operands.
Thus `while ready { … }` parses `ready` as the condition and `{` as the
body; `if (Point { x: 1, y: 2 }) == p { … }` works via the parenthesized
re-enable (struct literal as a bare `bool` condition is still a type error).
Rationale: disabling at all depths except clear delimiters is decidable
with the context flag in §7; "outermost only" is not (postfix/call parsing
would need lookahead past the literal).

## 4. Assignable expressions (replaces the `lvalue` production)

After parsing `expr` in `assign_or_expr_stmt`, if the next token is `=`
the parsed tree must be assignable; otherwise syntax error at the `=`
location ("invalid assignment target"). Assignable = any tree of these
node kinds, arbitrarily nested (parentheses produce no node):
`ND_IDENT`, `ND_FIELD_ACCESS`, `ND_INDEX`, `ND_UNARYOP` with `OP_DEREF`.
Everything else (`ND_BINOP`, `ND_CAST`, calls, literals, `OP_ADDR`, …) is
not assignable. Semantic phase additionally requires the root binding to
be a mutable `var` (or a field/index/deref chain ultimately rooted in a
`var`/parameter-derived pointer — parameters are immutable bindings,
§6, but writing *through* a parameter pointer is allowed) and rejects
assignment to `let`/const/parameters/function names with located errors.
`a.b.c = 1`, `a[i] = 1`, `*p = 1`, `s.f = 1`, `**pp = 1` are all grammatical.

## 5. Operators: precedence, associativity, types

Lowest to highest. All binary operators are **left-associative**; unary are
right-associative. Operand/result typing is `TYPE_SYSTEM.md` §4 (identical
operand types after literal typing; conditions must be `bool`).

| Prec | Operator(s) | Assoc | Operand types → result | Short-circuit |
|---:|---|---|---|---|
| 1 | `\|\|` | left | `bool × bool → bool` | **yes** — right evaluated only if left is false |
| 2 | `&&` | left | `bool × bool → bool` | **yes** — right evaluated only if left is true |
| 3 | `==` `!=` | left | identical types (int/uint/float/`bool`/`char`/pointer) `→ bool` | no |
| 4 | `<` `<=` `>` `>=` | left | identical numeric types, or pointers (§TYPE_SYSTEM) `→ bool` | no |
| 5 | `+` `-` | left | identical numeric `→` operand type; or pointer±`isize` `→` the pointer type (§TYPE_SYSTEM §3.1) | no |
| 6 | `*` `/` `%` | left | identical numeric (`%` integers only) `→` operand type | no |
| 7 | unary `-` `!` `*` (deref) `&` (address-of), `cast<T>(…)` | right | §TYPE_SYSTEM §4–§5; `&`/`*` per `MEMORY_MODEL.md` §2 | no |
| 8 | postfix `.` `[` `(` | left (applied repeatedly) | field/index/call per §3/§TYPE_SYSTEM | no |

Chained comparisons parse left-associatively and are then type errors:
`a < b < c` = `(a < b) < c` → `bool < c` rejected by the checker (no special
grammar rule). Only `&&`/`||`/`!` spell booleans; `and`/`or`/`not`/`as` are
identifiers (§1.4). There are no bitwise operators, no `++`/`--`, no compound
assignment (`+=` lexes as `+` then `=` → syntax error in statement position:
`x += 1` parses `x +` then expects an operand and finds `=` — error).
Evaluation order of operands (other than short-circuit) is unspecified in
v0.1.0 and programs must not depend on it (`MEMORY_MODEL.md` — no aliasing
guarantees either); the code generator's order is an implementation detail
(M5/M6 goldens freeze it per backend).

Expression → AST mapping (every construct):
literals → `ND_INT_LIT`/`ND_FLOAT_LIT`/`ND_CHAR_LIT`/`ND_STRING_LIT`/
`ND_BOOL_LIT`/`ND_NULL_LIT`; identifier → `ND_IDENT`; unary → `ND_UNARYOP`;
binary → `ND_BINOP`; cast → `ND_CAST` (children: type node, operand);
call → `ND_CALL` (children: callee, args…); index → `ND_INDEX`;
field → `ND_FIELD_ACCESS`; struct literal → `ND_STRUCT_LIT` with
`ND_FIELD_INIT` children; grouped `(e)` → node for `e` itself.
Qualified stdlib calls such as `io.println("…")` parse as
`ND_CALL` with callee `ND_FIELD_ACCESS(ND_IDENT io, println)`; the semantic
phase resolves that exact shape against import aliases before field-access
resolution (`LANGUAGE_SPEC.md` §1, `RUNTIME_AND_STDLIB.md` §2). Callee forms
other than identifiers and import-qualified names are grammatical but are
semantic errors in v0.1.0 (function types deferred).

## 6. Declarations and statements (semantic boundaries)

- **Module constant** (`const_decl`): `pub` allowed. The initializer must be
  a *constant expression*: numeric/char/bool literals, `null`,
  parenthesized forms (**string literals are excluded** — they are only
  usable as `println` arguments, `TYPE_SYSTEM.md` §2),
  `cast<T>(const)`, binary/unary
  operators over constant operands (with short-circuit semantics preserved
  conceptually at compile time), struct literals of constant fields, and
  references to module constants declared **earlier** in the same module
  (or `pub` constants of imported modules). Calls, index, deref, field
  access on non-constants, and references to `var`s are semantic errors.
  The value is evaluated at compile time and stored as static data
  (`HYDRO_IR.md` §2); its type must equal the declared type under the
  literal rules. Module-level mutable `var` does not exist in v0.1.0.
- **Parameters are immutable bindings** (HYD-DEC-020): assignment to a
  parameter name is a semantic error, exactly as for `let`. (Writing through
  a pointer parameter is fine.) This makes "assignment: `var` only"
  (`TYPE_SYSTEM.md` §4) complete.
- **Declarations:** no `for`/`break`/`continue` productions in v0.1.0;
  those words are identifiers (§1.4) — `break` as a variable name is legal
  v0.1.0 syntax. `if`/`while` bodies require blocks. No trailing commas in
  parameter lists, argument lists, or struct literals (a trailing comma is
  a syntax error at the `)`/`}`).
- **Structs:** ≥1 field (empty struct is a semantic error); duplicate field
  names are a semantic error; a `void` field is a semantic error.
- **Arrays:** length literal ≥ 1 (zero is a semantic error); length value
  must satisfy `len × sizeof(elem)` without u64 overflow (semantic error).
- **Imports** may appear before or after declarations (module item order is
  free); aliases are resolved over the whole module.
- Visibility: `pub` on functions/structs/constants only (grammar-enforced
  position); semantics in `LANGUAGE_SPEC.md` §1.

## 7. Recursive-Descent Parser Compatibility [DECIDED — HYD-DEC-016]

Strategy: one function per nonterminal, **iterative loops** for every
`{ … }` repetition and for precedence levels (no precedence-climbing
recursion needed; level functions call the next level). Statement dispatch
is on the first token. Maximum lookahead is **2 tokens** (current + one
peek), via `hydro_lexer_peek` (buffered in `LexerState`, `DATA_LAYOUT.md`
§7.1). Places needing the second token: struct-literal decision in
`primary` (IDENT followed by `{`), and nothing else — `else` handling
consumes terminators then needs only the current token.

| Parser function | Input pattern (first token(s)) | Lookahead | Consumes | AST result | Error if |
|---|---|---|---|---|---|
| `parse_module` | any | 1 | items…EOF | `ND_MODULE` | stray token at top level |
| `parse_import` | `import` | 1 | path, terminator | `ND_IMPORT` | missing ident/terminator |
| `parse_declaration` | [`pub`] `fn`/`struct`/`let` | 1 | decl | decl node | `pub` before non-decl |
| `parse_function` | `fn` | 1 | sig, block | `ND_FUNCTION` | missing `(`/block |
| `parse_struct_decl` | `struct` | 1 | fields | `ND_STRUCT_DECL` | missing field terminator (except before `}`) |
| `parse_type` | primitive name / IDENT / `[` | 1 | atomic + `*` suffixes | type node | reserved name misplaced; bad array len token |
| `parse_block` | `{` | 1 | statements, `}` | `ND_BLOCK` | EOF before `}` |
| `parse_statement` | `{`/`let`/`var`/`return`/`if`/`while`/other | 1 | statement | stmt node | — |
| `parse_return` | `return` | 1 (NEWLINE/`;`/`}` after decides value) | optional expr, terminator | `ND_RETURN_STMT` | junk after value |
| `parse_if` | `if` | 1 (+skip terminators for `else`) | cond (struct-lit suppressed), block, opt else | `ND_IF_STMT` | condition not followed by block |
| `parse_while` | `while` | 1 | cond, block | `ND_WHILE_STMT` | same |
| `parse_assign_or_expr` | other tokens | 1 | expr, opt `=` expr, terminator | `ND_ASSIGN_STMT`/`ND_EXPR_STMT` | `=` after non-assignable (§4) |
| `parse_expr` → level fns | operator/operand starts | 1 | expr | expr node | missing operand |
| `parse_unary` | `- ! * &` / other | 1 | op + recurrence, or postfix | `ND_UNARYOP`/postfix | dangling operator |
| `parse_postfix` | primary/cast start | 1 | suffixes | expr node | malformed index/call |
| `parse_cast` | `cast` | 1 | `<type>(expr)` + suffixes via postfix loop | `ND_CAST` | missing `< > ( )` |
| `parse_primary` | literal/`true`/`false`/`null`/IDENT/`(` | **2** | literal/name/group/struct literal | expr node | reserved type name as value; unterminated group |
| `parse_struct_literal` | IDENT `{` (flag-gated) | 1 | fields, `}` | `ND_STRUCT_LIT` | missing field/comma/`}` (semantic: wrong field set) |

Left-recursion audit (all productions): `or_expr…unary_expr` are
right-recursive-by-loop or by-operand-recursion only (`unary_expr` recurses
on its **right** operand). `type` fixed (§2.1). `postfix_expr` is a loop.
No indirect left recursion exists: every cycle passes through a consumed
token (operator, `(`, `[`, `.`, `(` in calls) before recurring.
Common prefixes: `let` at module level → `const_decl`; inside blocks →
`let_stmt` (context decides; same token). `IDENT {` (struct literal) vs
statement/block `{` resolved by §3.4 flag + 2-token lookahead.
FIRST sets for statement dispatch: `{`→block, `let var return if while`→
respective, else→`parse_assign_or_expr`. FOLLOW for `else`: after if-block,
skipped terminators then `else` or end of statement.
**Error recovery: none in v0.1.0** (HYD-DEC-004). First syntax error aborts
with `file:line:col` of the offending token; no AST is produced.
Newline skipping for the parser is exactly: lexer suppression (§1.2) does
the expression-internal work; the parser additionally skips `TK_NEWLINE`s
(a) after `{` of a struct literal and around its commas/`}`, (b) before
`else`, (c) via `skip_terminators` between statements. (Struct-literal
braces are not `[]`/`()` depth, so the lexer alone cannot suppress those.)

## 8. Examples and grammar tests (normative fixtures, M1/M2)

Every example below is a required fixture with the stated accept/reject
outcome (lexer token dumps for L-cases, parse accept/reject for P-cases,
semantic reject for S-cases in M3).

Valid (must parse):

```hydrolang
import std.io

fn main() -> i32 {
    io.println("Hello, Hydrolang!")
    return 0
}

fn add(a: i32, b: i32) -> i32 {
    return a + b
}

struct Point {
    x: f32
    y: f32
}

fn make_point() -> Point {
    return Point { x: 1.0, y: 2.0 }
}

fn demo() -> i32 {
    var total: i32 = 0
    var n: i32 = 0
    while n < 10 {
        total = total +
            n
        n = n + 1
    }
    if total > 0 && !(n == 0) {
        return total
    } else {
        return 0
    }
}
```

More valid forms (each its own fixture):

```hydrolang
var a: i32 = 1; var b: i32 = 2     // two statements, one line (P)
fn f(p: i32*) -> i32 { return *p } // deref statement (P)
fn g(p: i32*) -> i32 { *p = 3; return *p }   // assign-through-deref (P)
fn h() -> i32 { return cast<i32>(1.5) }      // cast then return (P)
fn k() -> i32 { var q: i32 = 0; return cast<i32>(q) } // cast postfix base (P)
fn m(a: [i32; 3]*) -> i32 { return (*a)[0] } // index of deref (P)
```

Valid literal forms: `0xFF`, 
`1_000`, `0b1010_0101`, `1.5e-3`, `1e5`, `'\x41'`, `"a\tb"`, `'a'`.
Invalid underscore placements are L-fixtures: `_1`, `1_`, `1__2`, `0x_1`.

Newline edge fixtures (lexer/parser level):

| # | Source fragment | Expected |
|---|---|---|
| N1 | `return\n42` inside `fn f() -> i32` | parses as bare return + expr stmt; **semantic** error (missing i32 return) |
| N2 | `var x: i32 = 1\n+ 2` | lexer: NEWLINE after `1`; parser syntax error at `+` |
| N3 | `var x: i32 = 1 +\n2` | one statement, valid |
| N4 | `let y = a\n.b` (a: struct var) | one expression (rule 2) |
| N5 | `if c {\n} \nelse {\n}` | valid (terminators skipped before else) |
| N6 | `x = (1 +\n2)` | valid (depth suppression) |
| N7 | `let s = "unterminated` | lexical error |
| N8 | `/* unterminated` | lexical error at comment start |
| N9 | `var x: i32 = 1 and 2` | syntax error (`and` is IDENT; juxtaposition) |
| N10 | `fn g() -> i32 = 42` | syntax error (missing block) |
| N11 | `while ready { }` (ready: bool var) | parses; `{ }` is body, not struct literal |
| N12 | `let p: Point = Point { x: 1.0 }` | parses; **semantic** error (missing field y) |
| N13 | `struct E {}` | parses as decl; **semantic** error (empty struct) |
| N14 | `let a: [i32; 0] = …` (type position) | **semantic** error (zero length) |
| N15 | `x += 1` | syntax error (§5) |
| N16 | `var i32: i32 = 3` | syntax error (reserved type name as binding) |
| N17 | `f(1,)` trailing comma | syntax error |
| N18 | `let c: char = 'é'` | lexical error (non-ASCII char unit) |
| N19 | `let s: i32 = 0b102` | lexical error (bad binary digit sequence: `0b10` then `2` adjacent-digit rule) |
| N20 | nested blocks / deep expr: `return -(*p + a[0].x) * cast<i32>(q) - f(1, g(2))` | parses |

Note on N19: `0b102` — after `0b10`, a digit `2` immediately following with
no separator is a lexical error ("digit in binary literal"), matching §1.5's
adjacent-letter rule applied to digits.