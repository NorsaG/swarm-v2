<!--
НАВИГАЦИЯ
Что это: шаблон бэклога инициативы. Копия живёт в docs/swarm/<initiative-slug>/BACKLOG.md.
Создаёт: product-planner (/mvp, /refactor). Редактирует: только оркестратор (/run-backlog).
Статусы и типы: PROTOCOL.md §4. Это единственный источник правды о прогрессе.
-->

# Backlog: <Initiative Title>

- **Initiative:** `<initiative-slug>`
- **Kind:** mvp | epic | refactor
- **Goal:** <one sentence>
- **Integration branch:** `swarm/<initiative-slug>`
- **Checkpoints:** per-wave            <!-- per-item | per-wave | none, см. PROTOCOL §7 -->
- **QA:** per-wave                    <!-- per-item | per-wave | release | off, см. PROTOCOL §10 -->
- **QA environment:** local           <!-- local (QA разворачивает сам) | имя/URL из STACK.md §12 -->
- **System / target ADR:** `docs/adr/ADR-XXXX-<slug>.md`
- **Assessment:** `docs/swarm/<initiative-slug>/ASSESSMENT.md` | n/a
- **Status:** draft | approved | running | done

## Items
| ID | Type | Title | Depends on | Module(s) | ADR | Status | Branch | Verdict | QA | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| F-01 | chore | Project skeleton & gates green | — | — | — | planned | | | | |
| F-02 | feature | <title> | F-01 | <module> | ADR-0002 | planned | | | | |
| Q-01 | qa | Release E2E regression | F-02 | — | — | planned | | | | |
<!-- Verdict = вердикт ревьюера; QA = последний вердикт qa-engineer + путь к RUN-отчёту. B-NN (bugfix) добавляет оркестратор по дефектам QA. -->

## Item Details
### F-02 — <title>
- **Goal / acceptance criteria:** <bullets, testable>
- **Scope out:** <bullets>
- **QA scope:** <что должно быть доказано e2e на уровне задачи — задание для qa-engineer>
- **Spec:** `docs/specs/SPEC-<slug>.md` (after stage 1; раздел E2E Test Charter)

<!-- Для refactor-step: обязательно поля "Change", "Behavior must stay", "Verification" -->
### R-03 — <title>
- **Change:** <what moves/renames/splits>
- **Behavior must stay:** <observable behavior that must not change>
- **Verification:** <tests that prove it; expected baseline delta, e.g. violations 42 → 35>

## Waves (computed by orchestrator)
| Wave | Items | Result |
|---|---|---|

## Log
<!-- Добавлять строку при каждом переходе статуса: дата | ID | from → to | коротко -->
| Date | Item | Transition | Note |
|---|---|---|---|
