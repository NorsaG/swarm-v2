<!--
НАВИГАЦИЯ
Что это: паспорт пресета — шаги установки и признаки автоопределения. Выполняется /swarm-init.
Новый пресет = новая папка рядом с таким же preset.md + STACK.md (все 12 разделов).
-->

# Preset: java-bigdata-spark

Java 17 · Gradle · Spark 3 · Hadoop/YARN · Oozie · Kafka · Spring Boot 3.x (services only) · Lombok.
Quality bar: simplicity, clean code, good tests; all tests green before a task is done. No mandatory linters or coverage thresholds.

## Install steps (executed by `/swarm-init`)
1. Copy `STACK.md` → `.claude/swarm/STACK.md`; adjust module layout to the real repo, Spark/Scala binary version (`_2.12` / `_2.13`, must match the cluster), cluster URLs if QA may use `dev`.
2. Copy `skills/spark-job/` → `.claude/skills/spark-job/`.
3. Build setup (only what is missing):
   - apply `templates/spark-test-jvm.gradle.kts` to job modules (Java 17 `--add-opens` for Spark tests) — translate to Groovy DSL if the repo uses it;
   - copy `templates/lombok.config` to the repo root;
   - copy `templates/ArchitectureTest.java.template` → `src/test/java/<base-package-path>/ArchitectureTest.java` (in a module that sees all classes, or one per module); set packages.
4. Merge `settings.permissions.json` `allow` entries into `.claude/settings.json`.
5. Optional CI: copy `ci/tests.yml` → `.github/workflows/`.

## Detection hints
`build.gradle` / `build.gradle.kts` / `settings.gradle*` with `org.apache.spark:spark-core` or `spark-sql`; folders `oozie/` or files `workflow.xml`.
