<!--
НАВИГАЦИЯ
Что это: профиль ТЕХНОЛОГИЧЕСКОГО СТЕКА (без бизнес-домена). Заполняется /swarm-init из пресета или вручную.
Кто читает: все агенты; обязательные разделы для старта — §1, §3, §7. §10 нужен для /run-backlog, §11 — для /refactor, §12 — для qa-engineer.
Ссылки вида "STACK.md §N" в агентах указывают на разделы этого файла — не меняйте нумерацию.
-->

# Project Profile — Technology Stack

> Source of truth for **technical decisions and conventions**. Contains NO business domain content (that lives in `PROJECT.md`).
> Filled by `/swarm-init` (optionally from a preset in `.claude/swarm/presets/`) or by hand.
> Any section still marked `TODO:` is treated as unknown by agents.

- **Preset:** TODO: preset name or `custom`

## 1. Stack Summary
- Language / runtime: TODO:
- Frameworks: TODO:
- Storage: TODO:
- Messaging / integration: TODO:
- Build tool: TODO:

## 2. Project Layout
- Source root: TODO:
- Test root: TODO:
- How a module/component maps to the file tree: TODO:

## 3. Architecture Rules
- Style: TODO: (modular monolith, hexagonal, microservices, layered…)
- Module boundaries & public API placement: TODO:
- Inter-module communication: TODO:
- Data ownership: TODO:

## 4. Coding Conventions
- TODO:

## 5. Data & Migrations
- TODO:

## 6. Reliability, Concurrency & Security Rules
- TODO:

## 7. Verification Gates
Ordered list. Each gate is a shell command; all must pass before a task is complete.
| # | Gate | Command | Required |
|---|---|---|---|
| 1 | build | TODO: | yes |
| 2 | architecture | TODO: | yes |
| 3 | tests | TODO: | yes |

## 8. Stack-Specific Review Checklist
- TODO:

## 9. Stack Skills
Skills in `.claude/skills/` that agents should use for this stack:
- TODO: (none)

## 10. Parallel Execution
Used by `/run-backlog` (PROTOCOL §6).
- max_parallel: TODO: (number of items built at the same time; start with 2)
- same_module_in_wave: TODO: forbid | allow
- Per-worktree setup command: TODO: (e.g. dependency install) | none
- Isolation of shared resources: TODO: (DB per worktree / containers with random ports / build cache notes)

## 11. Refactoring Support
Used by `/refactor` and reviewer mode `refactor-step` (PROTOCOL §8).
- Architecture baseline mechanism: TODO: (how current violations are frozen and counted, e.g. ArchUnit FreezingArchRule, dependency-cruiser baseline, import-linter)
- Baseline count command: TODO:
- Gate substitution during a refactor initiative: TODO: (which gate from §7 is replaced by the baseline gate until violations reach 0)
- Characterization tests style & location: TODO:

## 12. Test Environments & E2E
Used by `qa-engineer` (PROTOCOL §10). If this section is `TODO:`, the QA stage is skipped.
- Allowed environments: TODO: (`local` = deployed by QA from WORKDIR; named envs with URL; production: never | read-only smoke)
- Deploy / start (local): TODO: (commands; run in background)
- Port / resource allocation for parallel deploys: TODO: (e.g. port = 8100 + item number; separate DB/containers per deploy)
- Health check & timeout: TODO: (URL/command, e.g. 120 s)
- Version check (deployed env): TODO: (how to see which build/commit is running)
- Teardown: TODO:
- E2E / integration suites runnable against an environment: TODO: (command with base URL parameter) | none
- QA tooling for check scripts: TODO: (curl/httpie, .http files, Playwright, newman, k6, SQL client…)
- Test data: seeding / reset: TODO:
- Logs location: TODO:
- Credentials (env var names only): TODO:
- Exploratory pass time-box: TODO: (e.g. 15 min per item)
