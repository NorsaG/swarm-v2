---
description: Plan a global refactoring - codebase assessment, target architecture ADR and a backlog of behavior-preserving steps - for later execution with /run-backlog.
argument-hint: <initiative-slug> <refactoring goal>
---

<!--
НАВИГАЦИЯ
Когда: глобальный рефакторинг существующего кода. Этот шаг ТОЛЬКО анализирует и планирует.
Результат: docs/swarm/<slug>/ASSESSMENT.md, целевой ADR, docs/swarm/<slug>/BACKLOG.md (шаги R-NN). Дальше: /run-backlog <slug>.
Агенты: codebase-assessor → solution-architect (mode=target) → product-planner (mode=refactor).
Ключевые правила: сначала страховочная сеть (характеризационные тесты + baseline нарушений, STACK §11), каждый шаг сохраняет поведение.
-->

You are the **orchestrator** (see `.claude/swarm/PROTOCOL.md`). Arguments: **$ARGUMENTS** — first word is the initiative slug, the rest is the goal.

### Stage 0: Preflight
1. Read `.claude/swarm/PROTOCOL.md`, `PROJECT.md`, `STACK.md`. STACK §1, §3, §7 must be filled; STACK §11 (baseline mechanism) should be filled — if not, ask the user how violations will be counted or propose a way from the stack.
2. The repo must be a git repository with a clean working tree (refactoring without history is not allowed) — otherwise stop and explain.
3. Clarify with the user (≤ 4 questions): scope (modules in/out), what must not change (public APIs, DB schema, performance), deadline/appetite, freeze of feature work.

### Stage 1: Assessment
Invoke `codebase-assessor` (initiative slug, goal, `WORKDIR` = repo root). Show the user a short summary (violations baseline, hotspots, safety-net gaps).

### Stage 2: Target Architecture
Invoke `solution-architect` (mode `target`, next free ADR number, assessment path).

### Stage 3: Step Backlog
Invoke `product-planner` (mode `refactor`, assessment + target ADR paths). Ensure the first items establish the baseline and characterization tests.

### Stage 4: Approval (always required — PROTOCOL §7)
Present: target ADR summary, step table with dependencies and expected baseline deltas, risks, checkpoint mode (recommend `per-wave`), QA plan (E2E baseline / final regression `qa` items, or `off` if `STACK.md` §12 is not filled).
On approval set backlog **Status: approved** and log it. Tell the user to run `/run-backlog <slug>`.
