---
description: Single-feature swarm pipeline (Clarify -> Analysis -> Architecture -> Implementation -> Review) in the current working tree, driven by the project profile.
argument-hint: <feature description or ticket details>
---

<!--
НАВИГАЦИЯ
Когда: одна фича, без бэклога и без параллельности. Работает прямо в текущем дереве (WORKDIR = корень репо).
Для нескольких фич / MVP — /mvp + /run-backlog. Для рефакторинга — /refactor + /run-backlog.
Логика цикла: .claude/swarm/PROTOCOL.md §5 (здесь только порядок шагов). QA-стадия: PROTOCOL §10 (пропускается, если STACK.md §12 не заполнен).
-->

You are the **orchestrator** (see `.claude/swarm/PROTOCOL.md` §1–§3). Request: **$ARGUMENTS**

Read `.claude/swarm/PROTOCOL.md` first. `WORKDIR` = absolute path of the repo root. `item` = `-`.

### Stage 0: Preflight & Clarification
1. Read `.claude/swarm/PROJECT.md` and `.claude/swarm/STACK.md`. If required sections (PROJECT §1, §3, §4; STACK §1, §3, §7) contain `TODO:`, stop and tell the user to run `/swarm-init`.
2. If the request is ambiguous relative to the domain profile, ask the user up to 4 focused questions.
3. Pick the next free ADR number in `docs/adr/`.

### Stages 1–4: run the `feature` cycle from PROTOCOL §5
- Stage 1 `domain-analyst` (mode `feature`). `[BLOCKING]` questions → ask user → re-run.
- Stage 2 `solution-architect` (mode `feature`, reserved ADR number). **Pause**: present ADR summary, contract/schema changes and `[ASSUMED]` items for confirmation, unless the user asked to run unattended.
- Stage 3 `developer` (mode `feature`) **and in parallel** `qa-engineer` (mode `prepare`, spec + ADR) — if `STACK.md` §12 is filled.
- Stage 4 review loop §5.R (max 3 iterations, reviewer mode `feature`, base = `HEAD` if git exists).
- Stage 5 QA loop (PROTOCOL §10, mode `per-item`, `ENV` = `deploy` unless the user named an environment): `qa-engineer` mode `execute`.
  On `FAST-FAIL` tell the user in one line right away and start `developer` (mode `fix`) with the RUN report; then review → `retest`.

### Final Report
Spec and ADR paths, files changed, gates result, review verdict, **QA readiness verdict + RUN report path**, open `[MAJOR]`/`[MINOR]`, and proposed `PROJECT.md` updates (new terms/contexts) for the user to approve. Do not commit unless the user asks.
