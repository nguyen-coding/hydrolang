# Tests

No tests exist yet — suites are created with their milestones
(`docs/IMPLEMENTATION_PLAN.md`, `docs/TESTING_STRATEGY.md` §2):

`tests/toolchain/` (M0) · `lexer/` (M1) · `parser/`, `grammar/` (M2) ·
`semantic/`, `types/` (M3) · `ir/` (M4) · `backend_x86_64/`, `backend_aarch64/`,
`abi/` (M5/M6) · `memory/` (M7) · `stdlib/`, `e2e/` (M8/M10) · `cli/` (M9)

Until `tests/run_all.sh` lands at M10, run your milestone's suite script
directly and record environment + results. Never report a suite as passing
unless it was executed.
