---
description: Configure the swarm for this repository: fill the domain profile (PROJECT.md) and the stack profile (STACK.md), optionally from a preset.
argument-hint: [preset-name] [short description of the product]
---

<!--
НАВИГАЦИЯ
Когда: один раз при подключении роя к репозиторию (и при смене стека).
Пишет: .claude/swarm/PROJECT.md, .claude/swarm/STACK.md, + файлы из шагов установки пресета (skills, тесты, CI, permissions).
Пресеты: .claude/swarm/presets/<name>/preset.md
-->

Configure the swarm profile for this repository. Arguments (optional): **$ARGUMENTS**

## 1. Detect the stack
- Scan the repo for build/manifest files (`pom.xml`, `build.gradle*`, `package.json`, `pyproject.toml`, `go.mod`, `*.csproj`, `Cargo.toml`, …), source layout and existing architecture tests.
- List presets in `.claude/swarm/presets/*/preset.md` and match their "Detection hints".
- Propose a preset (or `custom`) to the user and confirm.

## 2. Fill `.claude/swarm/STACK.md`
- From a preset: follow that preset's `preset.md` install steps (copy `STACK.md`, stack skills, templates, permissions, CI), then adapt the copied `STACK.md` to the real repo (base package, paths, DB, build commands).
- Custom: fill every section from what you detected in the repo; ask the user only for what cannot be inferred (architecture style, gate commands, baseline mechanism).
- Verification gates (§7) must be real commands that work in this repo. Add them to `permissions.allow` in `.claude/settings.json`.
- §10 Parallel Execution: choose `max_parallel` conservatively (2) and describe how tests avoid shared ports/DBs.
- §11 Refactoring Support: may stay `TODO:` until the first `/refactor`.
- §12 Test Environments & E2E: needed for `qa-engineer`; ask the user which environments are allowed (never assume production), how to start the app locally and the health check. If left `TODO:`, the QA stage is skipped — tell the user.

## 3. Fill `.claude/swarm/PROJECT.md`
- Infer what you can from README, docs and code (existing modules → bounded contexts, entity names → glossary candidates).
- Interview the user for the rest, at most 4 questions per round: business purpose, actors, key terms, contexts and their ownership, business rules, sensitive data and compliance, integrations.
- Leave `TODO:` where the user has no answer yet; set **Status** to `active` when sections 1, 3 and 4 are filled.

## 4. Repository hygiene for the swarm
- If the repo is not a git repository, tell the user `/run-backlog` and `/refactor` need git and offer `git init` (do not run it without consent).
- Ensure `.worktrees/` and `qa/**/*.log` are in `.gitignore`; create `docs/specs/`, `docs/adr/`, `docs/swarm/`, `docs/qa/` if missing.

## 5. Report
Show what was filled, what is still `TODO:`, and which files were copied or changed. Do not modify application source code beyond what the preset install steps require.
