<!--
НАВИГАЦИЯ
Что это: профиль БИЗНЕС-ДОМЕНА (без технологий). Заполняется /swarm-init, дополняется через PROJECT-PROPOSAL от /mvp.
Кто читает: все агенты; обязательные разделы для старта — §1, §3, §4.
Ссылки вида "PROJECT.md §N" в агентах указывают на разделы этого файла — не меняйте нумерацию.
-->

# Project Profile — Business Domain

> Source of truth for the **business domain**. Contains NO technology decisions (those live in `STACK.md`).
> Filled by `/swarm-init` or by hand. Any section still marked `TODO:` is treated as unknown by agents.

- **Status:** TODO: draft | active

## 1. Business Overview
TODO: What the system does, for whom, and which business problem it solves (3–6 sentences).

## 2. Actors & Users
| Actor | Description | Key goals |
|---|---|---|
| TODO: | | |

## 3. Ubiquitous Language (Glossary)
| Term | Definition | Synonyms to avoid |
|---|---|---|
| TODO: | | |

## 4. Bounded Contexts / Modules
| Context | Responsibility | Owns (aggregates / data) | Talks to |
|---|---|---|---|
| TODO: | | | |

## 5. Business Rules & Invariants
- TODO: Rules that must always hold (e.g. "an order cannot be paid twice").

## 6. Sensitive Data (PII / Regulated)
- TODO: Data categories that must never be logged or exposed (e.g. email, phone, card number, medical data).
- Compliance regimes: TODO: (GDPR, PCI DSS, 152-FZ, HIPAA, none…)

## 7. Business NFR
- TODO: SLA, expected load, consistency expectations, audit requirements.

## 8. External Systems & Integrations
| System | Direction | Purpose | Reliability notes |
|---|---|---|---|
| TODO: | | | |

## 9. Out of Scope
- TODO:
