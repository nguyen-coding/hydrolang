# Hydrolang — Grammar (EBNF, proposed for v0.1.0)

Formalizes the proposed syntax from the brief. Examples in the brief are
**proposed, not immutable**; this document is the v0.1.0 grammar candidate.
Any change here requires updating lexer/parser tests together.

## 1. Lexical rules [Proposed]

- Whitespace: space, tab, carriage return are skipped. Newline is a
  significant token (`NEWLINE`) used as a statement/field terminator;
  multiple terminators collapse, and `;` is interchangeable with newline.
- Comments: `//` line comment; `/* … */` block comment (not nested).
- Identifiers: `[A-Za-z_][A-Za-z0-9_]*`.
- Keywords: `import pub fn let var struct if else while return true false
  and or not as cast null` — `and/or/not` **[Proposed]** as aliases for
  `&& || !`; finally pick one spelling set before parser milestone.
- Integer literals: decimal, `0x…` hex, `0b…` binary; `_` separators allowed.
- Float literals: decimal digits with `.` and optional `e[+-]digits`.
- Char literals: `'c'`, escapes `\\ \' \n \r \t \0 \xHH`.
- String literals: `"…"`, escapes as char plus `\"`; a literal may not span
  lines (use an escape). Length is known at compile time.
- Operators/punctuation: `+ - * / % == != < <= > >= && || ! = -> : ; , ( )
  { } [ ] . *` (pointer `*` reuses multiply token, disambiguated by parser).

## 2. Grammar (EBNF)

```ebnf
module        = { import | declaration } EOF
import        = "import" ident { "." ident } terminator
                (* namespace alias = last identifier; e.g. import std.io -> io *)

declaration   = [ "pub" ] ( function | struct_decl | const_decl )   (* pub = export *)

const_decl    = "let" IDENT ":" type "=" expr terminator        (* module-level const *)
function      = "fn" IDENT "(" [ params ] ")" [ "->" type ] block
params        = param { "," param }
param         = IDENT ":" type
struct_decl   = "struct" IDENT "{" { field terminator } "}"
field         = IDENT ":" type

type          = primitive
              | IDENT                       (* named struct / alias *)
              | type "*"                    (* pointer *)
              | "[" type ";" expr "]"       (* fixed array, expr = const int *)
primitive     = "void" | "bool" | "char"
              | "i8" | "i16" | "i32" | "i64" | "u8" | "u16" | "u32" | "u64"
              | "f32" | "f64" | "usize" | "isize"

block         = "{" { statement } "}"
statement     = let_stmt | var_stmt | assign_stmt | return_stmt
              | if_stmt | while_stmt | expr_stmt | block
let_stmt      = "let" IDENT [ ":" type ] "=" expr terminator
var_stmt      = "var" IDENT [ ":" type ] "=" expr terminator
assign_stmt   = lvalue "=" expr terminator
return_stmt   = "return" [ expr ] terminator
if_stmt       = "if" expr block [ "else" ( if_stmt | block ) ]
while_stmt    = "while" expr block
expr_stmt     = expr terminator
terminator    = NEWLINE | ";" | <before "}"> | <before EOF>

expr          = or_expr
or_expr       = and_expr { ("||" | "or") and_expr }
and_expr      = eq_expr { ("&&" | "and") eq_expr }
eq_expr       = rel_expr { ("==" | "!=") rel_expr }
rel_expr      = add_expr { ("<" | "<=" | ">" | ">=") add_expr }
add_expr      = mul_expr { ("+" | "-") mul_expr }
mul_expr      = unary { ("*" | "/" | "%") unary }
unary         = ("-" | "!" | "not") unary
              | "*" unary                       (* deref *)
              | "&" unary                       (* address-of *)
              | cast_expr
cast_expr     = "cast" "<" type ">" "(" expr ")" | postfix
postfix       = primary { "." IDENT | "[" expr "]" | "(" [ args ] ")" }
primary       = INT_LIT | FLOAT_LIT | CHAR_LIT | STRING_LIT
              | "true" | "false" | "null" | IDENT | "(" expr ")"

lvalue        = IDENT { "." IDENT | "[" expr "]" | "*" }
args          = expr { "," expr }
```

## 3. Rules and notes

- Omitted return type means `-> void`. Entry point is **`fn main() -> i32`**
  **[Approved shape]**: no parameters, `i32` result becomes the process exit
  code (see `ABI.md`).
- `let` binds immutably; `var` binds mutably. They are statements, not
  declarations, so function bodies and module level share the syntax.
- Type annotation `[ ":" type ]` on `let`/`var` is **[Proposed]** optional
  (inferred) locally, required for module-level `const_decl`.
- The `&`/`*` address/deref operators and `cast<T>(…)` are **[Proposed]**;
  alternative spellings (e.g. `as`) are **[Unresolved]** until the parser
  milestone freezes this grammar.
- Operator precedence (low→high): `||`, `&&`, equality, relational,
  additive, multiplicative, unary, postfix. All binary ops left-associative.
- Struct literal construction syntax (e.g. `Point { x: 1.0, y: 2.0 }`) is
  **[Unresolved]** — needed for any useful struct test; decide at parser
  milestone. Assignment/`if`/`while` bodies require blocks (no single-
  statement bodies) **[Proposed]**.
- Semicolon-free style from the brief examples is preserved by treating
  newline as a terminator token; this is the single most consequential
  lexer decision and must be tested with cases like expressions split
  across lines (v0.1.0: **not** allowed inside an expression except after
  an operator/comma/open bracket — exact continuation rule **[Unresolved]**).

## 4. Example (validates against this grammar)

```hydrolang
import std.io

fn main() -> i32 {
    io.println("Hello, Hydrolang!")
    return 0
}

fn add(a: i32, b: i32) -> i32 {
    return a + b
}
```
