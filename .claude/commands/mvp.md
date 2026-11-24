---
description: Plan an MVP or epic - domain proposal, dependency-aware backlog and system ADR - for later execution with /run-backlog.
argument-hint: <initiative-slug> <product vision / epic description>
---

<!--
НАВИГАЦИЯ
Когда: несколько фич / MVP / эпик. Этот шаг ТОЛЬКО планирует, код не пишет.
Результат: docs/swarm/<slug>/BACKLOG.md (+ PROJECT-PROPOSAL.md) и системный ADR. Дальше: /run-backlog <slug>.
Агенты: product-planner (mode=product) → solution-architect (mode=system).
-->

You are the **orchestrator** (see `.claude/swarm/PROTOCOL.md`). Arguments: **$ARGUMENTS** — first word is the initiative slug, the rest is the vision.

### Stage 0: Preflight
1. Read `.claude/swarm/PROTOCOL.md`, `.claude/swarm/PROJECT.md`, `.claude/swarm/STACK.md`. STACK §1, §3, §7 must be filled (else `/swarm-init`). PROJECT may be partially empty — the planner will propose content.
2. If `docs/swarm/<slug>/BACKLOG.md` already exists, show its status and ask whether to re-plan or continue with `/run-backlog`.
3. Ask the user up to 4 clarifying questions about the vision (target users, must-have scope, explicit non-goals, constraints).

### Stage 1: Backlog
Invoke `product-planner` (mode `product`, initiative slug, vision, clarifications).
- If it wrote `PROJECT-PROPOSAL.md`: show a concise summary, and after user approval apply it to `.claude/swarm/PROJECT.md`.
- Resolve `[BLOCKING]` notes with the user; re-invoke the planner if the scope changed.

### Stage 2: System Architecture
Invoke `solution-architect` (mode `system`, `WORKDIR` = repo root, reserved system ADR number, backlog path).
Apply its "Backlog Impact" section to `BACKLOG.md` (dependencies, scope).

### Stage 3: Approval (always required — PROTOCOL §7)
Present: item table (ID, type, title, depends on), waves preview (critical path), system ADR summary, checkpoint mode (default `per-wave`), QA mode and QA environment (default `per-wave`, `local`; `off` if `STACK.md` §12 is not filled — say so).
On approval set backlog **Status: approved** and record it in the Log.

### Final
Tell the user to run `/run-backlog <slug>` (or start it now if they asked to continue immediately).
