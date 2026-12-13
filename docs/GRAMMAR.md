# Hydrolang — Grammar (EBNF, FROZEN for v0.1.0 — Session 01.1)

- **Purpose:** the complete, deterministic syntax of Hydrolang v0.1.0,
  suitable for a recursive-descent parser.
- **Scope:** lexical rules, EBNF, precedence, valid/invalid examples.
- **Status:** FROZEN by decisions HYD-DEC-004/005 in `DECISION_LOG.md`.
  Changing this grammar requires a new decision-log entry and updating
  lexer/parser tests together.
- **Verification:** grammar acceptance/invalid-syntax test suites
  (`TESTING_STRATEGY.md` §2); not yet executed (no implementation exists).

## 1. Lexical rules [DECIDED — HYD-DEC-004]

- **Encoding:** source files are UTF-8. Invalid UTF-8 is a lexical error.
  Identifiers/keywords are ASCII; non-ASCII bytes may appear only inside
  string/char literals and comments.
- Whitespace: space, tab, carriage return are skipped. Newline (`\n`) is a
  significant token (`NEWLINE`) used as a statement/field terminator;
  runs of terminators (newlines and `;`) collapse into one, and `;` is
  interchangeable with newline. **Continuation:** a newline is ignored
  (not a terminator) when (a) the previous significant token is a binary
  operator, `=`, `->`, `:`, `,`, `.`, `(`, `[`, or the keywords `import`,
  `if`, `while`, `else`; or (b) the next significant token is `.` or `[`;
  or (c) the parser is inside `( )`/`[ ]` nesting depth ≥ 1. A newline
  after `return` **is** a terminator (`return` with no value).
  Implementation note: the lexer emits all NEWLINE tokens; the parser
  applies (a)/(b) via lookahead and (c) by skipping NEWLINEs while
  depth ≥ 1 — both rules are testable at lexer level with a token-dump.
- Comments: `//` line comment; `/* … */` block comment (not nested; an
  unterminated block comment is a lexical error).
- Identifiers: `[A-Za-z_][A-Za-z0-9_]*`.
- Keywords (the complete frozen list): `import pub fn let var struct if
  else while return true false cast null`. The spellings `and`, `or`,
  `not`, `as` are **not** keywords and not operators in v0.1.0 — they are
  ordinary identifiers. Boolean operators are only `&&`, `||`, `!`.
- Integer literals: decimal, `0x…` hex, `0b…` binary; single `_` separators
  allowed between digits; no suffixes in v0.1.0.
- Float literals: decimal digits with `.` and optional `e[+-]digits`
  (`1.5`, `1.5e-3`, `2.0`). A float literal must contain `.` or an
  exponent; hex floats are not supported.
- Char literals: `'c'`, escapes `\\ \' \n \r \t \0 \xHH` (exactly two hex
  digits). Unterminated/empty char literals are lexical errors.
- String literals: `"…"`, escapes as char plus `\"`; UTF-8 bytes allowed
  inside; a literal may not span lines. Length (in bytes, after escape
  decoding) is known at compile time.
- Operators/punctuation: `+ - * / % == != < <= > >= && || ! = -> : ; , ( )
  { } [ ] . &` (`*` serves as multiply, dereference, and pointer-type
  marker, disambiguated by parser context; `&` is address-of).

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
              | IDENT                       (* named struct type; type aliases DEFERRED, HYD-DEC-011 *)
              | type "*"                    (* pointer *)
              | "[" type ";" INT_LIT "]"    (* fixed array; length is a literal only *)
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
or_expr       = and_expr { "||" and_expr }
and_expr      = eq_expr { ("&&") eq_expr }
eq_expr       = rel_expr { ("==" | "!=") rel_expr }
rel_expr      = add_expr { ("<" | "<=" | ">" | ">=") add_expr }
add_expr      = mul_expr { ("+" | "-") mul_expr }
mul_expr      = unary { ("*" | "/" | "%") unary }
unary         = ("-" | "!") unary
              | "*" unary                       (* deref *)
              | "&" unary                       (* address-of *)
              | cast_expr
cast_expr     = "cast" "<" type ">" "(" expr ")" | postfix
postfix       = primary { "." IDENT | "[" expr "]" | "(" [ args ] ")" }
primary       = INT_LIT | FLOAT_LIT | CHAR_LIT | STRING_LIT
              | "true" | "false" | "null" | IDENT | "(" expr ")"
              | IDENT "{" struct_fields "}"   (* struct literal, see §3 *)
struct_fields = field_init { "," field_init }
field_init    = IDENT ":" expr

lvalue        = IDENT { "." IDENT | "[" expr "]" | "*" }
args          = expr { "," expr }
```

## 3. Rules and notes [DECIDED — HYD-DEC-004]

- Omitted return type means `-> void`. Entry point is **`fn main() -> i32`**:
  no parameters, `i32` result becomes the process exit code (`ABI.md` §3).
- `let` binds immutably; `var` binds mutably. They are statements, so
  function bodies and module level share the syntax.
- Type annotation on `let`/`var` is optional locally (inferred), required
  for module-level `const_decl`.
- `&`/`*` address/deref and `cast<T>(…)` are the only spellings; there is
  no `as` operator in v0.1.0.
- **Precedence table (low→high), all binary ops left-associative:**
  `||` (1) < `&&` (2) < `== !=` (3) < `< <= > >=` (4) < `+ -` (5) <
  `* / %` (6) < unary `- ! * &` (7, right-associative) < postfix
  `. [ (` (8). Parentheses override.
- **Struct literals [DECIDED]:** `Point { x: 1.0, y: 2.0 }` — every field
  of the struct must be initialized **exactly once**, in any order, comma-
  separated, no trailing comma. Duplicate or missing fields are semantic
  errors. A struct literal may not appear unparenthesized as an
  `if`/`while` condition (ambiguity with the body block); parenthesize it.
  Type and value namespaces are separate, so a struct type name and a
  variable may share a spelling.
- `if`/`while` bodies require blocks (no single-statement bodies).
- **Error recovery [DECIDED]:** none in v0.1.0. The parser stops at the
  first syntax error, reports `file:line:col`, and the compile fails with
  no output. (Deterministic recursive descent: one token of lookahead
  suffices for every production above; `lvalue` is parsed as a postfix
  expression and validated by the semantic phase.)
- **Deterministic parsing strategy:** hand-written recursive descent, one
  function per nonterminal above, statements dispatched on first token.

## 4. Examples

Valid:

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

Invalid (must be rejected):

```hydrolang
var x: i32 = 1 and 2          // 'and' is not an operator -> syntax error
let p: Point = Point { x: 1.0 }   // missing field 'y' -> semantic error
fn f() -> i32 {
    return
    42                        // newline after return: returns void, then error:
                              // unreachable statement is a syntax/semantic error
}
fn g() -> i32 = 42            // missing body block -> syntax error
let s: i32 = "unterminated    // lexical error
```
