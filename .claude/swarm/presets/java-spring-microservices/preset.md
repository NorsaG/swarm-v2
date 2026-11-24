<!--
НАВИГАЦИЯ
Что это: паспорт пресета — шаги установки и признаки автоопределения. Выполняется /swarm-init.
Новый пресет = новая папка рядом с таким же preset.md + STACK.md (все 12 разделов).
-->

# Preset: java-spring-microservices

Java 17 · Maven · Spring Boot 4 · Project Reactor/WebFlux · Solace · MariaDB (R2DBC) · Couchbase · Lombok.
Enterprise quality bar: TDD, Checkstyle + PMD/CPD + SpotBugs/FindSecBugs, JaCoCo ≥ 80%, OWASP Dependency-Check, ArchUnit (hexagonal).

## Install steps (executed by `/swarm-init`)
1. Copy `STACK.md` → `.claude/swarm/STACK.md`; set base package, service names, topic hierarchy, shared env URLs.
2. Copy `skills/reactive-solace-consumer/` → `.claude/skills/reactive-solace-consumer/`.
3. Quality tooling (if the build does not have it yet — otherwise only verify the settings match `STACK.md` §7):
   - merge `templates/quality-build.pom.xml` plugins into the service (or parent) `pom.xml`, filling the version properties with current stable versions;
   - copy `templates/config/checkstyle/checkstyle.xml` and `templates/config/pmd/ruleset.xml` into `config/…`; create empty `config/owasp/suppressions.xml`;
   - copy `templates/lombok.config` to the repo root.
   If existing code fails the new gates, do NOT fix it here: tell the user and propose a `/refactor` initiative or a `chore` item.
4. Copy `templates/HexagonalArchitectureTest.java.template` → `src/test/java/<base-package-path>/<service>/HexagonalArchitectureTest.java` per service; set the package.
5. Merge `settings.permissions.json` `allow` entries into `.claude/settings.json`.
6. Optional CI: copy `ci/quality-gates.yml` → `.github/workflows/`; add secret `NVD_API_KEY`.
7. Tell the user to set `NVD_API_KEY` locally (first Dependency-Check run downloads the NVD database and is slow).

## Detection hints
`pom.xml` with `spring-boot` 4.x parent/BOM and any of `solace`, `r2dbc-mariadb`, `spring-boot-starter-data-couchbase`, `spring-boot-starter-webflux`.
