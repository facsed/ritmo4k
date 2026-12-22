# Perimetri esclusivi

Checkout in `../worktrees/<area>` rispetto a ritmo4k, branch `wave2/<area>`. Ogni area possiede anche il proprio report `docs/coordination/results/<area>.md` nel relativo checkout.

- gameplay — `tests/smoke/gameplay_*`
- skin — `tests/smoke/skin_matrix*`
- timing — `tests/unit/core/test_router_clock*`
- performance — `tests/unit/perf/*frame*`
- android — `scripts/android_qa*`
- qa — `tests/smoke/ui_flow*, scripts/ui_flow*`
- release — `scripts/run_tests.ps1, scripts/test_build_timeout*`

Direzione gestisce integrazione e documentazione comune. Nessuna modifica a preset ordinari, dati privati o golden.
