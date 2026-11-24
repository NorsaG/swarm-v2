<!--
НАВИГАЦИЯ
Что это: профиль ТЕХНОЛОГИЧЕСКОГО СТЕКА (без бизнес-домена). Пресет java-bigdata-spark.
Акценты: ПРОСТОТА, чистый код, хорошие тесты, зелёные тесты обязательны. Без тяжёлых линтеров и порогов покрытия.
Кто читает: все агенты; обязательные разделы для старта — §1, §3, §7. §10 — /run-backlog, §11 — /refactor, §12 — qa-engineer.
Ссылки вида "STACK.md §N" в агентах указывают на разделы этого файла — не меняйте нумерацию.
-->

# Project Profile — Technology Stack

- **Preset:** java-bigdata-spark

## 1. Stack Summary
- Language / runtime: **Java 17**.
- Processing: **Apache Spark 3.x** (Spark SQL / Dataset API, Structured Streaming for streaming jobs) on **Hadoop** (HDFS) / **YARN**.
- Orchestration: **Apache Oozie** (workflows + coordinators).
- Messaging: **Apache Kafka** (Spring for Apache Kafka in services; Spark Kafka source/sink in jobs).
- Services: **Spring Boot 3.x** — only for long-running services (Kafka ingestion/consumers, REST, job triggering), never inside Spark jobs.
- Lombok (minimal use), **Gradle** (`./gradlew`, Kotlin or Groovy DSL as in the repo).

## 2. Project Layout
Gradle multi-project:
```
libs/<lib>/           shared plain-Java code: schemas, value objects, config parsing (no Spark, no Spring)
jobs/<job>/           Spark jobs: thin Main + pure transformation classes; Spark deps compileOnly; fat jar for spark-submit
services/<service>/   Spring Boot 3 apps (Kafka, REST)
oozie/<workflow>/     workflow.xml, coordinator.xml, job-<env>.properties (no secrets)
```
- Tests next to code: `src/test/java`. Small test data files in `src/test/resources/data/`.

## 3. Architecture Rules
- Style: **simple modular batch/stream pipelines**. Each job does one thing: read → transform → write. No framework inside jobs, no deep abstraction layers, no inheritance hierarchies for jobs.
- **Transformations are pure functions** `Dataset<Row> → Dataset<Row>` (static methods in small final classes), independent of I/O and configuration → unit-testable on a local SparkSession. `Main` only parses config, builds the session, reads, calls transformations, writes.
- Jobs never depend on `services/*`; services never depend on `jobs/*`; both may depend on `libs/*`. Spring is not on a job's classpath (avoids Jackson/Guava/Netty/logging conflicts with the cluster).
- Data ownership: each dataset (HDFS path / Hive table / Kafka topic) has one producing job or service, documented in the ADR; consumers only read.
- Contracts: dataset schemas are explicit (`StructType` constants in `libs`), Kafka message schemas versioned; changes are additive or a new versioned dataset/topic.
- Pipelines are wired by Oozie (batch) — jobs don't call each other.

## 4. Coding Conventions
- **Simplicity first (KISS/YAGNI):** the most straightforward working solution; no speculative generalization, no custom frameworks, no reflection magic. Readable > clever.
- Clean code: small classes and methods, intention-revealing names from the `PROJECT.md` glossary, no dead/commented-out code, no magic strings for column names (constants in the schema class).
- Spark: prefer built-in `functions.*` over UDFs; Dataset/DataFrame API over RDD; explicit schema on read (no `inferSchema` in production); no `collect()`/`toPandas`-style pulls of unbounded data to the driver; broadcast only small dimensions; avoid `repartition` unless justified; cache only when reused and unpersist.
- Java 17: `record` for config, value objects and Kafka DTOs. Spark bean encoders (`Encoders.bean`) need JavaBeans — use Lombok `@Data @NoArgsConstructor @AllArgsConstructor` only for such Spark row classes.
- Lombok minimal: `@RequiredArgsConstructor`, `@Slf4j`, `@Getter`, `@Builder`, the bean case above. No `@SneakyThrows`, no `val`/`var`, no experimental features (enforced in `lombok.config`).
- Spring services: constructor injection, `@ConfigurationProperties` records, no field injection.
- Configuration: all paths, dates, topics, thresholds come from arguments/properties — nothing environment-specific hardcoded.
- Logging: SLF4J; log counts and timings at stage boundaries, never row contents with personal data (`PROJECT.md` §6).

## 5. Data & Migrations
- Batch outputs are **idempotent**: rerunning a job for the same business date gives the same result — write partitioned by date with `SaveMode.Overwrite` and `spark.sql.sources.partitionOverwriteMode=dynamic`; no appends without dedupe keys.
- Storage formats: Parquet (or ORC) with explicit schema; partition columns documented in the ADR.
- Schema evolution: additive columns only; breaking change → new dataset path/table version + migration job; Hive DDL (if used) versioned in `ddl/` and applied by the deployment pipeline.
- Kafka topics: creation/config (partitions, retention, cleanup policy) versioned in `kafka/topics.yml` or the deployment repo, not created implicitly by apps.

## 6. Reliability, Concurrency & Security Rules
- Kafka consumers (Spring): manual/after-processing offset commit, idempotent processing (dedupe key), dead-letter topic for poison messages, bounded retries with backoff. Producers: `enable.idempotence=true`, `acks=all`.
- Structured Streaming: checkpoint location per query on HDFS, never shared; output sink idempotent or transactional; watermark for stateful aggregations.
- Spark resources (executors, memory, cores) set per job in Oozie/`spark-submit` config, not in code.
- Security: Kerberos via keytab/principal from the environment (never committed); no credentials in `job-*.properties`, code or logs; HDFS paths with least-privilege service users.

## 7. Verification Gates
A task is complete only when **all required gates are green**. Never skip or disable tests (`-x test`, `@Disabled`) to get green.
| # | Gate | Command | Required |
|---|---|---|---|
| 1 | build | `./gradlew compileJava compileTestJava` | yes |
| 2 | tests & checks | `./gradlew check` (all unit tests incl. local-Spark tests, `*ArchitectureTest`, Oozie XML validation test) | yes |
| 3 | job packaging | `./gradlew assemble` (fat jars for `jobs/*`, boot jars for `services/*`) | yes — reviewer; developer when build files changed |

## 8. Stack-Specific Review Checklist
- Simplicity: could this be simpler? Unnecessary abstractions, generic frameworks, or premature optimization are `[MAJOR]`.
- Transformations pure and unit-tested; `Main` thin; no Spring in jobs; config not hardcoded.
- Spark pitfalls: schema inference, `collect()` on big data, UDF where a built-in exists, unjustified shuffles/repartitions, cache without unpersist, skewed joins without handling, non-serializable closures.
- Idempotent writes (dynamic partition overwrite) and correct partitioning; reruns safe.
- Kafka: commit after processing, DLT, idempotent producer/consumer.
- Oozie: workflow has error → kill/notification path, retries configured for transient actions, no secrets in properties, coordinator dataset dependencies correct.
- Tests: each transformation tested on small explicit datasets including nulls, duplicates, empty input and boundary dates; assertions order-independent; no tests depending on cluster or wall-clock time.

## 9. Stack Skills
- `spark-job` — structure of a simple, testable Spark job + its unit test and Gradle test setup for Java 17.

## 10. Parallel Execution
- max_parallel: 2 (local Spark tests are CPU/memory heavy).
- same_module_in_wave: forbid (one job/service per item in a wave).
- Per-worktree setup command: none (Gradle cache shared; set `org.gradle.workers.max=2` in `gradle.properties` if the machine struggles).
- Isolation of shared resources: Spark tests use `local[2]` with temporary directories (JUnit `@TempDir`); Kafka tests use Testcontainers/`@EmbeddedKafka` with random ports; no shared HDFS/Kafka in tests.

## 11. Refactoring Support
- Architecture baseline mechanism: ArchUnit `FreezingArchRule` for module rules (jobs ↛ Spring, jobs ↛ services, transformations ↛ I/O); store `archunit_store/` in git.
- Baseline count command: `./gradlew test --tests '*ArchitectureBaselineTest'` then count violation lines in `archunit_store/`.
- Gate substitution during a refactor initiative: `*ArchitectureTest` inside gate #2 is replaced by `*ArchitectureBaselineTest` (must not grow) until violations reach 0; all other tests stay mandatory.
- Characterization tests style & location: `src/test/java/.../characterization/` — run the job's transformation (or whole `run(spark, config)` on local paths) on a fixed input sample and compare with a stored expected output (`src/test/resources/characterization/`), order-independent.

## 12. Test Environments & E2E
- Allowed environments: `local` (Spark local mode + Kafka in Docker, deployed by QA); `dev` cluster — add YARN RM / Oozie / HDFS URLs here if QA may use it; production: never.
- Deploy / start (local): `docker compose -f compose.e2e.yml -p e2e-<item> up -d` (Kafka), `./gradlew assemble`, then `spark-submit --master local[2] --class <Main> jobs/<job>/build/libs/<job>-all.jar <args with local paths under qa/<item>/data>`; services via `./gradlew :services:<service>:bootRun --args='--server.port=<port>'` in background.
- Dev cluster (only if listed): `spark-submit --master yarn --deploy-mode cluster …`, `oozie job -oozie $OOZIE_URL -config oozie/<wf>/job-dev.properties -run`, status `oozie job -info <id>`, logs `yarn logs -applicationId <id>`, data `hdfs dfs -ls|-cat`.
- Port / resource allocation for parallel deploys: service `<port>` = 8100 + numeric part of item ID; compose project `e2e-<item>`; job input/output under `qa/<item>/data/` (git-ignored).
- Health check & timeout: services `curl -sf http://localhost:<port>/actuator/health` → `UP` within 120 s; jobs — `spark-submit` exit code 0 and `_SUCCESS` marker in the output path.
- Version check (deployed env): service `/actuator/info`; jobs — jar name/version logged at start; on cluster — `yarn application -status`.
- Teardown: stop services; `docker compose -p e2e-<item> down -v`; delete `qa/<item>/data/output*`; on cluster — remove the QA HDFS directory used.
- E2E / integration suites runnable against an environment: none by default; QA scripts compare job output with expected datasets (`spark-sql`/`parquet-tools` or a small Spark check script).
- QA tooling for check scripts: `spark-submit`/`spark-sql` local, `kcat` or `kafka-console-producer/consumer` (in the Kafka container), `curl` + `jq`, `hdfs dfs`, `oozie` CLI (cluster).
- Test data: seeding / reset: small generated datasets in `qa/<item>/data/input` (synthetic only), Kafka test messages from `qa/<item>/messages/*.json`.
- Logs location: `spark-submit` stdout → `qa/<item>/job.log` (git-ignored); cluster — `yarn logs`.
- Credentials (env var names only): `KRB5_PRINCIPAL`, `KRB5_KEYTAB` (path), `OOZIE_URL`.
- Exploratory pass time-box: 15 min per item (focus: rerun idempotency, empty/late/duplicate input, schema drift, large-partition behavior on a sample).
