<!--
НАВИГАЦИЯ
Что это: профиль ТЕХНОЛОГИЧЕСКОГО СТЕКА (без бизнес-домена). Пресет java-spring-microservices.
Акценты: максимально чистый enterprise-код, TDD, обязательные PMD/Checkstyle/SpotBugs, покрытие ≥ 80%, проверка уязвимостей, зелёные тесты.
Кто читает: все агенты; обязательные разделы для старта — §1, §3, §7. §10 — /run-backlog, §11 — /refactor, §12 — qa-engineer.
Ссылки вида "STACK.md §N" в агентах указывают на разделы этого файла — не меняйте нумерацию.
-->

# Project Profile — Technology Stack

- **Preset:** java-spring-microservices

## 1. Stack Summary
- Language / runtime: **Java 17** (records, sealed types, switch expressions, `instanceof` pattern matching; no Java 21+ features).
- Frameworks: **Spring Boot 4** (Spring Framework 7, Jakarta EE), **Project Reactor** / Spring WebFlux (reactive end-to-end), Lombok.
- Storage: **MariaDB** via Spring Data R2DBC (`r2dbc-mariadb`); **Couchbase** via Spring Data Couchbase (reactive repositories).
- Messaging: **Solace PubSub+** (Spring Cloud Stream Solace binder or Solace Spring Boot starter — verify the version supports Spring Boot 4 before adding).
- Build tool: **Maven** (`./mvnw`), one service = one Maven module (or one repository).
- Quality: Checkstyle, PMD (+CPD), SpotBugs + FindSecBugs, JaCoCo (≥ 80%), OWASP Dependency-Check, ArchUnit.

## 2. Project Layout
- Service root: `<service>/` with `src/main/java`, `src/test/java` (unit, `*Test`), `src/integrationTest` is NOT used — integration tests live in `src/test/java` named `*IT` and run by Failsafe.
- Packages per service (hexagonal / ports & adapters), base `<base-package>.<service>`:
  - `domain.model`, `domain.service` — pure Java business logic. No Spring, no Reactor, no persistence/messaging types.
  - `application.port.in` (use-case interfaces), `application.port.out` (repository/publisher/client interfaces), `application.service` (use-case implementations; Reactor types allowed).
  - `adapter.in.web` (WebFlux controllers/handlers, DTOs), `adapter.in.messaging` (Solace consumers).
  - `adapter.out.persistence` (R2DBC/MariaDB), `adapter.out.couchbase`, `adapter.out.messaging` (Solace publishers, outbox relay), `adapter.out.client` (WebClient to other services).
  - `config` — Spring configuration only.
- Quality configs: `config/checkstyle/checkstyle.xml`, `config/pmd/ruleset.xml`, `config/owasp/suppressions.xml`, `lombok.config` at repo root.
- API contracts: `src/main/resources/api/openapi.yaml` (REST), `src/main/resources/api/asyncapi.yaml` or `docs/events/` (Solace topics + payload schemas).

## 3. Architecture Rules
- Style: **Microservices**, each service internally **hexagonal**. Dependencies point inward: adapters → application → domain. Enforced by ArchUnit (`templates/HexagonalArchitectureTest.java.template`).
- A service owns its data: its MariaDB schema and Couchbase bucket/scope. **No shared databases, no cross-service queries.** Other services' data is obtained via their API or events.
- Inter-service communication:
  - Async (preferred) — domain events over Solace topics `<domain>/<service>/<event>/v<N>` (topic hierarchy agreed in the system ADR); consumers use durable queues subscribed to topics.
  - Sync — REST via `WebClient` only through an `application.port.out` interface, with timeouts, bounded retries and circuit breaker (Resilience4j).
- Contracts are versioned and backward compatible: additive changes only within a version; breaking change → new topic/endpoint version and deprecation period. Contract tests (Spring Cloud Contract or schema validation tests) for every published API/event.
- Consistency between DB change and published event: **transactional outbox** (outbox table in the service schema + relay publisher). Never publish to Solace inside a DB transaction.

## 4. Coding Conventions
- **Clean enterprise code:** SOLID, small cohesive classes (≤ ~200 lines), methods ≤ ~20 lines, no God services, intention-revealing names from the `PROJECT.md` glossary, no commented-out code, no `TODO` without ticket ID.
- Java 17 idioms: `record` for DTOs, commands, queries, events, value objects; `sealed` interfaces for result/state types; immutability by default (`final` fields, unmodifiable collections).
- Constructor injection only (`@RequiredArgsConstructor`); no field/setter injection.
- **Lombok** (rules enforced in `lombok.config`): allowed — `@RequiredArgsConstructor`, `@Slf4j`, `@Getter`, `@Builder`, `@Value`, `@EqualsAndHashCode`/`@ToString` with explicit includes; forbidden — `@Data`, `@SneakyThrows`, `val`/`var`, experimental features; `@Setter` only in persistence adapter entities. Prefer `record` over `@Value`.
- Errors: domain errors as `sealed` result types or specific exceptions; map to RFC 9457 Problem Details in `adapter.in.web`; never swallow exceptions; never return `null` (use `Optional` / `Mono.empty()`).
- **Reactor rules:** no `.block()`/`.subscribe()` in production code (single documented exception: messaging-binder boundary, see skill `reactive-solace-consumer`); no blocking I/O on event-loop threads (BlockHound active in tests); unavoidable blocking → `Schedulers.boundedElastic()`; every remote call has `.timeout(...)`; retries only `Retry.backoff(n, …)` with a bound and only for idempotent operations; propagate tracing/MDC via Micrometer context propagation.
- **Development workflow — TDD wherever feasible:** write a failing test for the next behavior (red) → minimal code to pass (green) → refactor with tests green. Domain and application layers are always test-first; adapters at least test-alongside. The developer report lists the tests written first.
- Logging: SLF4J with parameterized messages, structured (JSON) in non-local profiles, correlation ID in MDC; no PII/secrets (`PROJECT.md` §6).

## 5. Data & Migrations
- MariaDB: **Flyway** migrations (`src/main/resources/db/migration`, `V<yyyymmddHHMM>__<desc>.sql`), forward-only, backward-compatible with the previous service version (expand → migrate → contract). Tables prefixed by service short name.
- Optimistic locking: `@Version` on R2DBC aggregate roots; Couchbase documents use CAS (`@Version` in Spring Data Couchbase).
- Couchbase: scopes/collections/indexes defined as versioned scripts in `src/main/resources/couchbase/` applied by the deployment pipeline/startup migrator; every N1QL query must be backed by an index (no primary-index scans in production).
- Reactive transactions via `TransactionalOperator`/`@Transactional` (R2DBC) — short, no remote calls inside. No distributed transactions across MariaDB and Couchbase: use outbox/events and design for eventual consistency.

## 6. Reliability, Concurrency & Security Rules
- Solace consumers: guaranteed messaging, ack only after successful processing, **idempotent** (processed-message table keyed by message ID, in the same transaction as the state change), poison messages → DMQ after bounded redelivery; consumer concurrency configured explicitly.
- All outbound calls (WebClient, Couchbase, Solace) have connect/response timeouts; Resilience4j circuit breaker + bulkhead on synchronous dependencies.
- Security: Spring Security (WebFlux) with OAuth2 resource server (JWT) unless the system ADR says otherwise; method-level authorization for use cases; validate all input (`jakarta.validation` on DTOs, size limits on payloads); parameterized queries only; secrets only from environment/secret store, never in `application*.yml` committed values; Actuator endpoints restricted (`health`, `info` public only).
- Dependencies: no dependency with known CVSS ≥ 7 (OWASP Dependency-Check); suppressions only with justification and expiry date in `config/owasp/suppressions.xml`.

## 7. Verification Gates
A task is complete only when **all required gates are green**. Never skip or disable tests (`-DskipTests`, `@Disabled`, excluding from coverage) to get green.
| # | Gate | Command | Required |
|---|---|---|---|
| 1 | build | `./mvnw -B -q test-compile` | yes |
| 2 | static analysis | `./mvnw -B -q checkstyle:check pmd:check pmd:cpd-check spotbugs:check` | yes |
| 3 | architecture | `./mvnw -B -q test -Dtest='*ArchitectureTest' -Dsurefire.failIfNoSpecifiedTests=false` | yes |
| 4 | tests + coverage | `./mvnw -B verify` (unit + `*IT` with Testcontainers; JaCoCo check: line ≥ 80%, branch ≥ 80%) | yes |
| 5 | dependency vulnerabilities | `./mvnw -B org.owasp:dependency-check-maven:check` (needs `NVD_API_KEY` env var) | yes — developer: when `pom.xml` changed; reviewer: always |

## 8. Stack-Specific Review Checklist
- Hexagonal dependency direction; domain free of Spring/Reactor/infrastructure types; adapters thin.
- Reactor: no `.block()`/`.subscribe()` outside the documented boundary; no blocking calls in chains; `timeout` on every remote call; bounded retries only on idempotent ops; errors handled, not swallowed (`onErrorResume` with logging/mapping); no nested `subscribe`.
- Solace: idempotent consumer, ack after processing, DMQ configured, topic follows naming/versioning; event payload is a versioned `record`; outbox used for DB+event changes.
- Data: Flyway migration backward compatible; `@Version`/CAS on aggregates; Couchbase queries index-backed; no cross-service data access.
- Tests: TDD evidence (tests cover each acceptance criterion and edge case), `StepVerifier` for reactive code, Testcontainers ITs for adapters (MariaDB, Couchbase, Solace), contract tests for published APIs/events, no `Thread.sleep` in tests (use `StepVerifier.withVirtualTime`/Awaitility). Coverage ≥ 80% achieved by meaningful assertions, not by trivial getters tests.
- Security: input validation, authZ on use cases, no secrets/PII in logs, FindSecBugs findings resolved, Dependency-Check clean.
- Clean code: Checkstyle/PMD/CPD clean without blanket suppressions; any `@SuppressWarnings`/`// NOPMD`/`CHECKSTYLE:OFF` has a justification comment.

## 9. Stack Skills
- `reactive-solace-consumer` — idempotent Solace consumer + outbox publisher pattern for this stack.

## 10. Parallel Execution
- max_parallel: 2 (Couchbase and Solace Testcontainers are memory-heavy; raise only on a strong machine).
- same_module_in_wave: forbid (one service per wave item unless items touch different services).
- Per-worktree setup command: none (`~/.m2` shared; each worktree has its own `target/`).
- Isolation of shared resources: integration tests use Testcontainers with random host ports only; no fixed ports, no shared external DB/broker in tests; `@SpringBootTest(webEnvironment = RANDOM_PORT)`.

## 11. Refactoring Support
- Architecture baseline mechanism: ArchUnit `FreezingArchRule.freeze(...)` around the hexagonal rules; store `archunit_store/` in git; the store may only shrink.
- Baseline count command: `./mvnw -B -q test -Dtest='*ArchitectureBaselineTest'` then count violation lines in `archunit_store/`.
- Gate substitution during a refactor initiative: gate #3 (`*ArchitectureTest`) is replaced by `*ArchitectureBaselineTest` (must not grow) until violations reach 0. Gates #2, #4 (incl. 80% coverage) and #5 are never substituted.
- Characterization tests style & location: `src/test/java/.../characterization/*CharacterizationIT` — `WebTestClient` against the running context + Testcontainers, asserting current responses, persisted state and published events.

## 12. Test Environments & E2E
- Allowed environments: `local` (deployed by QA from WORKDIR); shared envs (`dev`, `sit`) — add name + base URL here; production: never.
- Deploy / start (local): `docker compose -f compose.e2e.yml -p e2e-<item> up -d` (Solace PubSub+ standard, MariaDB, Couchbase with init script), then `./mvnw -B -q -pl <service> spring-boot:run -Dspring-boot.run.profiles=e2e -Dspring-boot.run.arguments=--server.port=<port>` in background (or `java -jar target/<service>.jar` after `./mvnw -B -q package -DskipTests` — packaging only, tests were already green in gates).
- Port / resource allocation for parallel deploys: `<port>` = 8100 + numeric part of item ID (8100 for wave/integration deploys); compose project `e2e-<item>`; broker/DB ports mapped to free host ports and passed via env vars.
- Health check & timeout: `curl -sf http://localhost:<port>/actuator/health` → `UP` within 240 s (Couchbase init is slow).
- Version check (deployed env): `GET /actuator/info` (build-info + git commit).
- Teardown: stop the service process; `docker compose -p e2e-<item> down -v`.
- E2E / integration suites runnable against an environment: `./mvnw -B verify -Pe2e -De2e.baseUrl=<url>` if the `e2e` profile exists; contract tests against the deployed provider if configured.
- QA tooling for check scripts: `curl` + `jq`, `.http` files, Solace `sdkperf` (publish/consume test messages), Solace SEMP v2 monitor API (queue depth, DMQ content), MariaDB `mariadb` CLI, Couchbase `cbq`.
- Test data: seeding / reset: Flyway + `qa/<item>/seed.sql`, Couchbase `qa/<item>/seed.n1ql`; reset = teardown with `-v`.
- Logs location: service stdout redirected to `qa/<item>/app.log` (git-ignored); broker logs via `docker compose logs`.
- Credentials (env var names only): `E2E_TOKEN` (JWT for test user), `SOLACE_ADMIN_USER`/`SOLACE_ADMIN_PASSWORD`, `MARIADB_PASSWORD`, `COUCHBASE_PASSWORD`.
- Exploratory pass time-box: 20 min per item (focus: retries/redelivery, duplicates, timeouts of dependencies, authZ).
