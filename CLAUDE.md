<!--
НАВИГАЦИЯ
Что это: корневые правила для всех агентов. Сам по себе почти пустой — подтягивает профиль проекта через @-импорт.
Домен → .claude/swarm/PROJECT.md · Стек → .claude/swarm/STACK.md · Процесс роя → .claude/swarm/PROTOCOL.md
Карта комплекта и сценарии → README.md
-->

# Engineering Standards

All agents and subagents must follow this file and the project profile it imports.
The profile is split in two independent parts:

- **Business domain** — glossary, bounded contexts, business rules, sensitive data: @.claude/swarm/PROJECT.md
- **Technology stack** — architecture rules, conventions, migrations, verification gates, review checklist, parallel execution, refactoring support, test environments & E2E: @.claude/swarm/STACK.md

Swarm process (roles, communication, report format, backlog, worktrees, checkpoints) is defined in `.claude/swarm/PROTOCOL.md` — read it when running any swarm command.

If a required section of either profile still contains `TODO:`, run `/swarm-init` before feature work.

## Universal Rules (any domain, any stack)
- Respect module boundaries and data ownership exactly as `STACK.md` §3 and `PROJECT.md` §4 define them.
- Use the ubiquitous language from `PROJECT.md` §3 in code, tests and docs.
- Never log or expose sensitive data listed in `PROJECT.md` §6; never log secrets or credentials.
- Never perform remote calls inside an active database transaction; keep transactions short.
- All external calls have explicit timeouts; mutation entry points and event handlers are idempotent.
- Schema changes only through versioned migrations.
- Specs live in `docs/specs/`, ADRs in `docs/adr/`, initiatives (backlogs, assessments) in `docs/swarm/<initiative>/`, QA scenarios and run reports in `docs/qa/<item>/`, QA check scripts in `qa/<item>/`.
- Never push, rewrite git history, or merge into the user's main branch without an explicit request.

## Mandatory Verification Gates
Before marking any implementation task complete, run every required gate from `STACK.md` §7 in order, and report the results.
