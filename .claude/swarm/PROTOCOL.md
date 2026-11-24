<!--
НАВИГАЦИЯ
Что это: единый протокол роя — роли, как агенты обмениваются данными, формат отчёта,
         жизненный цикл задачи, работа с git worktree, контрольные точки, QA и быстрая обратная связь (§10).
Кто читает: все команды (/feature, /mvp, /refactor, /run-backlog, /qa, /swarm-status) и все агенты.
Правило: команды НЕ дублируют логику отсюда, а ссылаются на разделы (§N).
Меняете процесс — меняйте здесь.
-->

# Swarm Protocol

## §1. Roles
| Agent | Invoked in | Writes | Never does |
|---|---|---|---|
| `product-planner` | `/mvp`, `/refactor` | `docs/swarm/<initiative>/BACKLOG.md`, `PROJECT-PROPOSAL.md` | code, architecture |
| `codebase-assessor` | `/refactor` | `docs/swarm/<initiative>/ASSESSMENT.md` | code changes |
| `domain-analyst` | feature cycle | `docs/specs/SPEC-<slug>.md` | storage/tech decisions, code |
| `solution-architect` | feature cycle, `/mvp`, `/refactor` | `docs/adr/ADR-XXXX-<slug>.md` | full implementations |
| `developer` | feature / refactor-step / chore / fix | source, tests, migrations | commits, merges, backlog edits |
| `principal-reviewer` | after every `developer` run | nothing (report only) | any file change |
| `qa-engineer` | QA stage (§10): prepare / execute / retest / regression | `docs/qa/**`, `qa/**` (scenarios, run reports, check scripts) | application code, unit tests, build files |
| **Orchestrator** (main session running a command) | — | `BACKLOG.md`, git branches/worktrees/commits/merges | writing feature code itself |

## §2. Communication Model
- Hub-and-spoke: agents never call each other. Only the orchestrator invokes agents (Agent tool) and only the orchestrator talks to the user.
- Each agent starts with a fresh context: the orchestrator MUST pass everything needed in the prompt — mode, item ID, artifact paths, `WORKDIR`, findings to fix.
- Shared memory = files on disk (profile, backlog, specs, ADRs, code). Pass **paths**, never paste artifact contents.
- Agents return only the report from §3. Details go into files.
- After a context compaction or in a new session the orchestrator re-reads `PROTOCOL.md` and the initiative `BACKLOG.md` — the backlog is the source of truth for progress, not memory.

## §3. Agent Report Contract
Every agent ends its final message with exactly this block (≤ 15 lines total, no code dumps):
```
## REPORT
agent: <name>   mode: <mode>   item: <ID or ->
status: done | blocked | failed
artifacts: <comma-separated paths written/changed>
gates: <gate=pass|fail ...> | n/a
verdict: APPROVED | CHANGES REQUIRED                       (reviewer)
         READY | READY WITH ISSUES | NOT READY | FAST-FAIL | ENV-BLOCKED   (qa-engineer)
         n/a                                                    (others)
blockers: <count> → <path or inline list, ≤ 5 lines>
questions: <BLOCKING questions for the user, or none>
summary: <≤ 5 lines>
```

## §4. Initiative & Backlog
- An **initiative** is one MVP, epic or refactoring: folder `docs/swarm/<initiative-slug>/`.
- `BACKLOG.md` follows `.claude/swarm/templates/BACKLOG.md`. Only the orchestrator edits it (planner creates it).
- **Item types:** `feature` (new behavior), `refactor-step` (behavior-preserving change), `chore` (bootstrap, tooling, CI), `qa` (initiative-level E2E run, e.g. release regression or e2e baseline), `bugfix` (defect found by QA after merge; ID `B-NN`).
- **Statuses:** `planned → specified → designed → in-dev → in-review → approved → [in-qa] → merged → [in-qa] → verified`; side states `qa-failed`, `blocked`, `cancelled`.
  `in-qa` happens before `merged` when QA mode is `per-item`, after it when `per-wave`; with QA mode `off` the final status is `merged`.
- ADR numbers are **reserved in the backlog at planning time** (column `ADR`) so parallel items never collide.
- Update the item row and append to the Log section after every stage transition.

## §5. Item Cycles
`WORKDIR` = directory where the item is built: repo root for `/feature`, the item worktree for `/run-backlog` (§6).

**feature**
1. `domain-analyst` (mode `feature`) → spec. `[BLOCKING]` questions → ask user, re-run. Status `specified`.
2. `solution-architect` (mode `feature`, reserved ADR number) → ADR. Status `designed`. Checkpoint `per-item` (§7).
3. `developer` (mode `feature`) → status `in-dev`.
4. Review loop (§5.R).
5. QA (§10), if QA mode ≠ `off`. `qa-engineer` mode `prepare` runs **in parallel with stage 3** (input: spec with E2E Test Charter + item QA scope + ADR).

**refactor-step** — the step description in the backlog + target ADR replace spec/ADR:
1. `developer` (mode `refactor-step`).
2. Review loop with reviewer mode `refactor-step`.

**chore** — `developer` (mode `chore`) → review loop (mode `feature`).

**bugfix** — `developer` (mode `fix`, input = QA RUN report + defect IDs) → review loop (mode `feature`) → `qa-engineer` mode `retest`.

**qa** — `qa-engineer` mode `regression` (or `prepare` + `execute` for an e2e baseline) on the integration branch; each critical/major defect becomes a new `bugfix` item `B-NN` in the backlog.

**§5.R Review loop (max 3 iterations)**
- `principal-reviewer` with the same mode, `WORKDIR`, spec/ADR paths. Status `in-review`.
- `CHANGES REQUIRED` → `developer` (mode `fix`) with the blocker list → reviewer again.
- `APPROVED` → status `approved`. After 3 failed iterations → status `blocked`, record blockers in the backlog, continue with independent items, report to the user.

## §6. Parallel Execution (git worktrees)
Requires a git repository. Limits and isolation rules come from `STACK.md` §10.
- **Integration branch:** `swarm/<initiative-slug>`, created from the current branch at the first run. All merges go here; the user's main branch is never touched.
- **Per item:** `git worktree add .worktrees/<ID> -b swarm/<initiative-slug>/<ID> swarm/<initiative-slug>`; `WORKDIR` = absolute path of `.worktrees/<ID>`. Record the branch in the backlog.
- Agents working in a worktree use absolute paths under `WORKDIR` and run gates as `cd "<WORKDIR>" && <gate command>`.
- **Waves:** a wave = all `planned` items whose dependencies are done (`merged`; or `verified` when QA mode is `per-wave`), capped at `max_parallel`. Run their cycles in parallel (multiple Agent calls in one message).
- **Integrate (sequential, one item at a time):**
  1. Orchestrator commits in the worktree: `git -C <WORKDIR> add -A && git -C <WORKDIR> commit -m "<type>(<ID>): <title>"`.
  2. On the integration branch: `git merge --no-ff swarm/<initiative-slug>/<ID>`.
  3. Merge conflict → `git merge --abort`; `developer` (mode `fix`) merges the integration branch into the item branch inside the worktree and resolves; reviewer re-checks; retry.
  4. Run all required gates on the integration branch. Failure → `developer` (mode `fix`, `WORKDIR` = repo root) → gates again; still failing → revert the merge, mark item `blocked`.
  5. Success → status `merged`, `git worktree remove .worktrees/<ID>`, `git branch -d swarm/<initiative-slug>/<ID>`, commit the backlog update.
- Never `git push`, never rewrite history, never merge into the user's main branch — that is the user's decision.

## §7. Human Checkpoints
Set in the backlog header `checkpoints:`
- `per-item` — pause after each item's ADR (stage 2) for approval.
- `per-wave` (default for initiatives) — pause after each wave with a summary.
- `none` — unattended; only `[BLOCKING]` questions and `blocked` items stop the run.
Plans (`BACKLOG.md`, system/target ADR) are ALWAYS approved by the user before execution starts.

## §8. Reviewer Modes
- `feature` — full checklist of the reviewer agent.
- `refactor-step` — additionally: behavior unchanged (no new features, public contracts unchanged unless the step says so), characterization tests still pass, architecture violations count not increased vs baseline (`STACK.md` §11).

## §9. Failure Handling
- Agent `status: failed` (tooling/environment) → retry once, then mark item `blocked` with reason.
- Refactor initiatives only: a gate may be replaced by the baseline gate exactly as `STACK.md` §11 "Gate substitution" defines (violations must not grow); record this in the backlog header.
- Never weaken or skip a gate, delete tests, or edit the baseline to make a step pass — report instead.

## §10. QA Stage & Fast Feedback
**Test task source.** QA never defines scope itself: `domain-analyst` writes the spec section "E2E Test Charter"; `product-planner` writes "QA scope" per backlog item and plans `qa` items. Missing/ambiguous charter → QA returns `[BLOCKING]` questions.

**QA mode** (backlog header `QA:`, `/feature` uses `per-item`; requires `STACK.md` §12 filled, otherwise treat as `off` and say so):
- `per-item` — QA `execute` in the item `WORKDIR` after review `APPROVED`, before merge (needs parallel-safe deploy per `STACK.md` §12).
- `per-wave` (default for initiatives) — after all wave items are merged: deploy the integration branch once (`WORKDIR` = repo root) and run QA `execute` for every merged item of the wave.
- `release` — only `qa` items planned in the backlog (typically one final regression).
- `off`.

**QA loop (max 3 iterations per item):**
- `READY` → `verified` (or proceed to merge in `per-item`). `READY WITH ISSUES` → same, minor defects recorded in item Notes.
- `NOT READY` → status `qa-failed`; `developer` (mode `fix`, input = RUN report path + defect IDs) → `principal-reviewer` → `qa-engineer` `retest`.
- `ENV-BLOCKED` → retry once; then report to the user (environment issue, not a code defect) and mark the item `blocked`.
- After 3 failed QA iterations → `blocked`, defects listed in the backlog.

**Fast feedback (Class A — elementary runtime errors):**
- QA stops at the first Class A defect and returns `FAST-FAIL` immediately (fail-fast is the default).
- The orchestrator reacts **at once, without waiting for the wave or other parallel agents**:
  1. tells the user in one line: item, defect ID, one-line symptom, RUN report path (and sends a push notification if the run is unattended and the tool is available);
  2. starts `developer` (mode `fix`) with the RUN report — Class A fixes skip the per-wave checkpoint;
  3. after the fix passes review, starts `qa-engineer` `retest` to continue the interrupted run.
- Class B (verification / complex) defects are collected in a full RUN report and handled by the normal QA loop.

**Artifacts:** `docs/qa/<item>/SCENARIOS.md`, `docs/qa/<item>/RUN-NNN.md`, `qa/<item>/` scripts — committed together with the item (they are part of its branch).
