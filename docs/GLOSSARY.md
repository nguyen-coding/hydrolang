# Hydrolang — Glossary

| Term | Meaning in this project |
|---|---|
| hydro | The Hydrolang compiler executable (Assembly). |
| `.hyd` | Hydrolang source file extension. |
| `hydro.toml` | Project configuration file (schema: `RUNTIME_AND_STDLIB.md` §5). |
| Hydro IR | Architecture-independent intermediate representation (`HYDRO_IR.md`). |
| Backend | Per-architecture IR→GNU-as lowering (`backend/x86_64/`, `backend/aarch64/`); no shared instruction-selection code. |
| Runtime | Assembly services linked into *generated* programs (`_start`, arena allocator). Distinct from the compiler. |
| Stdlib | Assembly library modules a program may import (`std.io`); linked only on import+reference. |
| Intrinsic | Compile-time-only language feature (`cast`, literal typing); no runtime code. |
| Generated operation | Inline code emitted by a backend at a use site (division, indexing, struct copy). |
| Tooling | Dev-only aids (shell scripts, `as`, `ld`, qemu, `readelf`); never inside generated programs. |
| Platform ABI | SysV AMD64 (x86-64) / AAPCS64 (AArch64) per `ABI.md`; Hydrolang functions follow it. |
| UB | Undefined behavior as defined by `MEMORY_MODEL.md`/`TYPE_SYSTEM.md`; no diagnostics guaranteed. |
| Arena | Bump allocator over mmap chunks; `free` no-op, `arena_reset` wholesale (HYD-DEC-008). |
| DECIDED/SPECIFIED/… | Status taxonomy in `PRD.md` header. SPECIFIED ≠ IMPLEMENTED ≠ VERIFIED. |
| Golden file | Expected-output fixture compared byte-for-byte; changes need review. |
