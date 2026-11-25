# Claude Code Swarm — универсальный рой разработки

Рой субагентов для одной фичи, MVP или глобального рефакторинга. Не привязан ни к бизнес-домену, ни к стеку: домен и стек задаются профилем проекта.

## Сценарии

| Задача | Команды | Что происходит |
|---|---|---|
| Подключить рой к репозиторию | `/swarm-init [пресет] [описание]` | Заполняет `STACK.md` (из пресета) и `PROJECT.md` (интервью) |
| Одна фича | `/feature <описание>` | Анализ → ADR → (подтверждение) → код → ревью, в текущем дереве |
| MVP / эпик | `/mvp <slug> <видение>` → `/run-backlog <slug>` | Бэклог + системный ADR → (подтверждение) → волны параллельных фич в git worktree |
| Глобальный рефакторинг | `/refactor <slug> <цель>` → `/run-backlog <slug>` | Аудит кода → целевой ADR → шаги без изменения поведения → (подтверждение) → волны |
| E2E-проверка отдельно | `/qa <spec \| ID \| slug> [env]` | qa-engineer: сценарии → развёртывание/стенд → прогон → отчёт о готовности |
| Где остановились | `/swarm-status [slug]` | Только чтение: прогресс, блокеры, QA-вердикты, worktree |

`/run-backlog` можно прерывать и запускать снова: состояние хранится в `docs/swarm/<slug>/BACKLOG.md`.

## Карта комплекта

```
CLAUDE.md                        корневые правила; @-импортирует PROJECT.md и STACK.md
.claude/
  settings.json                  разрешения: git-операции роя; запрещены push/rebase/reset --hard
  agents/                        ЯДРО — общие роли (не правятся под проект)
    00-product-planner.md        бэклог из видения (product) или из аудита (refactor)
    01-domain-analyst.md         спецификация фичи (DDD)
    02-solution-architect.md     ADR: feature | system (MVP) | target (рефакторинг)
    03-developer.md              код: feature | refactor-step | chore | fix
    04-principal-reviewer.md     ревью-гейт: feature | refactor-step
    05-codebase-assessor.md      аудит существующего кода (только чтение)
    06-qa-engineer.md            ручной/e2e QA: prepare | execute | retest | regression, fail-fast
  commands/                      сценарии (оркестраторы)
    swarm-init.md  feature.md  mvp.md  refactor.md  run-backlog.md  qa.md  swarm-status.md
  skills/create-adr/             общий шаблон ADR
  skills/dropapp-deploy/         /dropapp-deploy: Jenkins → image → версия в helm → kustomize → validate → wipe → apply → scale → verify
  swarm/
    PROTOCOL.md                  ★ процесс: роли, общение, отчёт, статусы, worktree, чекпоинты, QA (§10)
    PROJECT.md                   ★ профиль ДОМЕНА (глоссарий, контексты, правила, PII)
    STACK.md                     ★ профиль СТЕКА (архитектура, гейты, ревью, параллельность, рефакторинг, e2e-окружения §12)
    templates/BACKLOG.md         шаблон бэклога инициативы
    presets/                     готовые стеки (STACK.md, preset.md, skills, templates, ci, permissions)
      java-spring-microservices/ Java 17 · Spring Boot 4 · Reactor · Solace · MariaDB · Couchbase (enterprise, TDD)
      java-bigdata-spark/        Java 17 · Gradle · Spark 3 · YARN · Oozie · Kafka · Spring Boot 3 (простота)
```

Артефакты в целевом репозитории:
```
docs/specs/SPEC-<slug>.md        спецификации фич
docs/adr/ADR-XXXX-<slug>.md      архитектурные решения
docs/swarm/<initiative>/         BACKLOG.md, ASSESSMENT.md, PROJECT-PROPOSAL.md
docs/qa/<item>/                  SCENARIOS.md (e2e-сценарии), RUN-NNN.md (отчёты о готовности)
qa/<item>/                       небольшие скрипты проверок qa-engineer
.worktrees/<ID>/                 временные рабочие копии задач (в .gitignore)
ветки swarm/<slug>, swarm/<slug>/<ID>   интеграционная ветка и ветки задач
```

## Пресеты стеков

| | `java-spring-microservices` | `java-bigdata-spark` |
|---|---|---|
| Стек | Java 17, Maven, Spring Boot 4, WebFlux/Reactor, Solace, MariaDB (R2DBC), Couchbase, Lombok | Java 17, Gradle, Spark 3, Hadoop/YARN, Oozie, Kafka, Spring Boot 3.x (только сервисы), Lombok |
| Архитектура | микросервисы, внутри — гексагональная (ArchUnit), outbox, идемпотентные консьюмеры | job = read → чистая трансформация → write; Spring не попадает в джобы |
| Код | максимально чистый enterprise, TDD | KISS/YAGNI, минимум абстракций |
| Гейты (`STACK.md` §7) | build · Checkstyle+PMD/CPD+SpotBugs/FindSecBugs · ArchUnit · `verify` с JaCoCo ≥ 80% (line+branch) · OWASP Dependency-Check (CVSS ≥ 7) | build · `./gradlew check` (все тесты, ArchUnit, проверка Oozie) · сборка jar |
| Skill | `reactive-solace-consumer` | `spark-job` |
| Шаблоны | `quality-build.pom.xml`, checkstyle.xml, PMD ruleset, `lombok.config`, `HexagonalArchitectureTest` | Gradle-настройки тестов Spark на Java 17, `lombok.config`, `ArchitectureTest` |

В обоих пресетах задача считается завершённой только при зелёных тестах. Пропускать или отключать тесты ради зелёного результата запрещено.

Пример подключения: `/swarm-init java-spring-microservices Платёжная платформа` или `/swarm-init java-bigdata-spark Витрины продаж`.

## Как общаются агенты

Звезда: агенты не вызывают друг друга, всем управляет оркестратор (сессия, в которой запущена команда).
Вход агента — промпт с режимом, ID задачи, `WORKDIR` и путями к артефактам. Выход — блок `## REPORT` (PROTOCOL §3).
Общая память — файлы на диске. Подробно: `.claude/swarm/PROTOCOL.md` §1–§3.

## Где что менять

| Хочу изменить | Файл |
|---|---|
| Бизнес-термины, модули, правила, PII | `.claude/swarm/PROJECT.md` |
| Стек, гейты, чек-лист ревью, параллельность, стенды и e2e-инструменты | `.claude/swarm/STACK.md` |
| Режим QA, fail-fast, классы дефектов | `.claude/swarm/PROTOCOL.md` §10, `.claude/agents/06-qa-engineer.md` |
| Процесс: статусы, лимит итераций ревью, чекпоинты, git-схему | `.claude/swarm/PROTOCOL.md` |
| Поведение конкретной роли | `.claude/agents/0N-*.md` |
| Порядок шагов сценария | `.claude/commands/*.md` |
| Новый стек | новая папка в `.claude/swarm/presets/` (`preset.md` + `STACK.md` с разделами 1–12) |

Нумерацию разделов в `PROJECT.md`, `STACK.md` и `PROTOCOL.md` не меняйте: агенты ссылаются на неё (`STACK.md §7` и т.п.).
В каждом файле в начале есть блок `НАВИГАЦИЯ`: что это, кто вызывает, что читает и пишет.

## QA и обратная связь

- Задание на тестирование даёт `domain-analyst` (раздел **E2E Test Charter** в спеке) или `product-planner` (**QA scope** задачи и `qa`-задачи `Q-NN`). Сам QA объём не придумывает.
- Сценарии (`prepare`) готовятся параллельно с разработкой, прогон (`execute`) идёт после ревью: на задачу (`per-item`), на волну (`per-wave`, по умолчанию) или только релизный (`release`).
- **Класс A** — элементарная runtime-ошибка (не стартует, 5xx, падение основного сценария). QA сразу прерывает прогон (`FAST-FAIL`), оркестратор одной строкой сообщает вам и тут же отдаёт исправление разработчику, не дожидаясь конца волны.
- **Класс B** — ошибки верификации и сложные дефекты: полный RUN-отчёт с шагами, ожидаемым и фактическим результатом, логами и подозреваемой областью. После слияния такие дефекты становятся задачами `B-NN`.
- Вердикты: `READY` · `READY WITH ISSUES` · `NOT READY` · `FAST-FAIL` · `ENV-BLOCKED`.

## Предусловия

- `git` (для `/run-backlog` и `/refactor` обязателен).
- Гейты из `STACK.md` §7 реально выполняются в репозитории.
- Для CI-ревью: секрет `ANTHROPIC_API_KEY` в GitHub.
- Долгий запуск без участия человека: `claude -p "/run-backlog <slug> --checkpoints none"`. Безопасность тогда держится на `settings.json` и отдельных ветках.

## Известные ограничения

- Агенты не могут спрашивать пользователя напрямую: вопросы помечаются `[BLOCKING]` и собираются оркестратором раз в волну.
- Параллельность ограничена `max_parallel` и ресурсами машины (сборки и тесты запускаются в каждом worktree).
- Сливать `swarm/<slug>` в основную ветку и пушить — решение человека, рой этого не делает.
