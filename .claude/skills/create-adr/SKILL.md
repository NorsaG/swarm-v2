---
name: create-adr
description: Creates standardized Architecture Decision Records (ADR) with Mermaid component/sequence diagrams. Stack-agnostic; uses terms from the project profile.
---

<!--
НАВИГАЦИЯ
Что это: общий шаблон ADR (не зависит от стека). Читает solution-architect во всех режимах.
Номер ADR резервирует оркестратор/планировщик (PROTOCOL §4), агент его не выбирает сам в /run-backlog.
-->

# Architecture Decision Record (ADR) Template

Save new ADRs to `docs/adr/ADR-XXXX-<kebab-case-title>.md` (increment `XXXX` based on existing files in `docs/adr/`, start at `0001`).
Use module/context names from `.claude/swarm/PROJECT.md` §4 and technical terms from `.claude/swarm/STACK.md`.

```markdown
# ADR-XXXX: <Title>

- **Status:** Proposed | Accepted | Superseded by ADR-YYYY
- **Date:** YYYY-MM-DD
- **Spec:** `docs/specs/SPEC-<slug>.md`
- **Affected Modules:** `<module-a>`, `<module-b>`

## 1. Context & Problem Statement
<Business requirement (from the spec), architectural forces, NFRs.>

## 2. Decision
<Module responsibilities, public APIs/contracts, events, communication style — expressed in the stack's idiom from STACK.md.>

### Contracts
<Exact signatures / field lists of new or changed commands, queries, events, DTOs, endpoints.>

## 3. Architecture Diagram
```mermaid
sequenceDiagram
    participant ModuleA
    participant ModuleB
    ModuleA->>ModuleB: <Command / Event>
```

## 4. Data & Schema Impact
- `<owned table / collection / topic>`: <fields, indexes, versioning, migration step>

## 5. Considered Alternatives
- <Alternative> — rejected because <reason>.

## 6. Consequences & Trade-offs
- **Positive:** <…>
- **Negative / Risks:** <…>
- **Mitigations:** <…>
- **Deviations from STACK.md:** <none | rule + justification>
```
