---
description: Execute an approved initiative backlog in parallel waves using git worktrees - per-item cycles, review loops, sequential integration and gates. Resumable.
argument-hint: <initiative-slug> [--items F-02,F-03] [--max-waves N] [--checkpoints per-item|per-wave|none]
---

<!--
НАВИГАЦИЯ
Когда: после /mvp или /refactor, когда BACKLOG.md в статусе approved. Можно прерывать и запускать снова — продолжит с места.
Источник правды: docs/swarm/<slug>/BACKLOG.md. Логика: PROTOCOL §4 (статусы), §5 (циклы), §6 (worktrees/слияние), §7 (контрольные точки), §10 (QA и FAST-FAIL).
Оркестратор (эта сессия) сам код НЕ пишет: только вызывает агентов, ведёт git и бэклог.
-->

You are the **orchestrator**. Arguments: **$ARGUMENTS**

### Stage 0: Load state
1. Read `.claude/swarm/PROTOCOL.md` (whole), `.claude/swarm/STACK.md` §7, §10, §11, and `docs/swarm/<slug>/BACKLOG.md`.
2. Backlog status must be `approved` or `running` — otherwise stop and point to `/mvp` / `/refactor`.
3. Git preconditions (PROTOCOL §6): repository exists; `.worktrees/` is listed in `.gitignore` (add it if missing); create or check out the integration branch `swarm/<slug>`.
   **Worktrees only see committed files:** commit on the integration branch everything agents need — `CLAUDE.md`, `.claude/`, `docs/` (profile, system/target ADR, backlog, assessment) — via `git add CLAUDE.md .claude docs .gitignore && git commit -m "chore(swarm): <slug> plan"`. Do the same after every backlog update you want visible in later worktrees.
4. **Resume:** for items in `in-dev`/`in-review`/`approved` with an existing worktree — continue their cycle from the current status; if the worktree is missing, reset the item to `planned`. Items in `blocked` are skipped unless listed in `--items`.
5. Set backlog Status `running`; checkpoint mode = argument or backlog header.

### Stage 1: Wave loop
Repeat until no runnable items remain (or `--max-waves` reached):
1. **Compute the wave** (PROTOCOL §6): `planned` items with all dependencies `merged`, filtered by `--items`, capped at `STACK.md` §10 `max_parallel`; never put two items touching the same module into one wave if §10 forbids it. Record it in the Waves table.
2. **Prepare** a worktree and branch per item; record branch; run the stack's per-worktree setup from STACK §10 if any.
3. **Run item cycles in parallel** (PROTOCOL §5, per item type), launching independent agent calls for different items in the same message. Pass every agent: mode, item ID, absolute `WORKDIR`, artifact paths, reserved ADR number, base branch `swarm/<slug>`.
   - `[BLOCKING]` questions from any item → collect them, ask the user once per wave, continue those items after answers.
   - Checkpoint `per-item`: pause each feature after its ADR for approval.
   - QA (PROTOCOL §10): start `qa-engineer` mode `prepare` for each feature in parallel with its `developer`. QA mode `per-item` → run the QA loop in the item worktree after review `APPROVED`, before integration.
4. **Integrate** `approved` items one by one (PROTOCOL §6 "Integrate"), updating statuses and the Log after each step.
5. **Wave QA** (QA mode `per-wave`): deploy the integration branch (`WORKDIR` = repo root, `ENV` from backlog header) and run `qa-engineer` mode `execute` for the merged items of the wave; QA loop per PROTOCOL §10, fixes go to the integration branch. `qa` items (`Q-NN`) run when their dependencies are done; critical/major defects from them become `bugfix` items `B-NN` (add rows + details with the RUN report path).
6. **Fast feedback:** whenever any agent returns `verdict: FAST-FAIL`, handle it immediately as PROTOCOL §10 says (one-line message to the user, `developer` fix, review, `retest`) — do not wait for the rest of the wave.
7. **Wave report** (short): merged / verified / blocked items, review and QA verdicts, gate results on the integration branch, open defects and `[MAJOR]` findings, next wave preview. Checkpoint `per-wave` → wait for the user's "continue".

### Stage 2: Finish
- When all items are `verified` (or `merged` with QA `off`) / `cancelled`: backlog Status `done`; final gate run on `swarm/<slug>`.
- Final report: what was delivered, **feature readiness per item (QA verdict + RUN report)**, blocked items with reasons, open QA defects, open `[MAJOR]`/`[MINOR]`, proposed `PROJECT.md` updates collected from specs.
- Tell the user the integration branch name; merging it into their main branch or pushing is **their** decision — do not do it.
