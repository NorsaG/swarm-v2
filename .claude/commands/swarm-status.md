---
description: Show the status of swarm initiatives - backlog progress, current wave, blocked items, worktrees - without changing anything.
argument-hint: [initiative-slug]
---

<!--
НАВИГАЦИЯ
Когда: посмотреть, где рой остановился. Только чтение — ничего не меняет.
-->

Read-only. Arguments: **$ARGUMENTS**

1. If no slug is given, list all `docs/swarm/*/BACKLOG.md` with kind, status and counts by item status.
2. For the given (or the single running) initiative show:
   - item table grouped by status; blocked items with reasons and blockers;
   - QA: last readiness verdict per item with RUN report path (`docs/qa/<item>/RUN-*.md`), open defects (Class A first);
   - current/last wave and its result; next runnable items;
   - `git worktree list` and branches `swarm/<slug>/*` (flag orphaned worktrees);
   - last 10 Log entries.
3. Suggest the next command (`/run-backlog <slug>`, resolve blockers, `/mvp` re-plan…). Do not modify any file.
