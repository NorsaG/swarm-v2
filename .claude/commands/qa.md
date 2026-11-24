---
description: Standalone E2E QA run - prepare scenarios and/or test a feature or initiative on a local deploy or an already deployed environment, and report readiness.
argument-hint: <spec path | item ID | initiative-slug> [env: local | <name/URL from STACK.md §12>] [--prepare-only] [--no-fail-fast]
---

<!--
НАВИГАЦИЯ
Когда: отдельно от пайплайна — проверить фичу/инициативу на стенде, перепроверить после ручных правок, прогнать регресс.
Агент: qa-engineer. Правила: PROTOCOL §10. Окружения и инструменты: STACK.md §12.
Ничего не мержит и не исправляет код; дефекты только описывает.
-->

You are the **orchestrator** (see `.claude/swarm/PROTOCOL.md` §2, §3, §10). Arguments: **$ARGUMENTS**

1. Read `PROTOCOL.md` §10 and `STACK.md` §12. If §12 is `TODO:`, stop and ask the user to fill it (or run `/swarm-init`).
2. Resolve the target:
   - spec path → item `-`, charter = its "E2E Test Charter";
   - item ID → find it in `docs/swarm/*/BACKLOG.md` (QA scope + spec);
   - initiative slug → mode `regression` over all its items with scenarios.
   If there is no charter / QA scope, stop: the test task must come from `domain-analyst` or `product-planner` — offer to run the analyst for the spec first.
3. Environment: `local` (default) → `ENV=deploy`, `WORKDIR` = repo root; otherwise the named environment — it must be listed as allowed in §12.
4. If `docs/qa/<item>/SCENARIOS.md` is missing or older than the spec → `qa-engineer` mode `prepare`. Stop here with `--prepare-only`.
5. `qa-engineer` mode `execute` (or `regression`), `fail_fast` = false only with `--no-fail-fast`.
6. Report to the user: readiness verdict, RUN report path, defects (Class A first, one line each). On `FAST-FAIL` say it first, in one line. If the item belongs to a backlog, update its QA column and Log; offer to run `developer` (mode `fix`) for the defects — do not start it without consent.
