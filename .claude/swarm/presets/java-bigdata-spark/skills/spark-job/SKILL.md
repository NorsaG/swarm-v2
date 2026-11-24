---
name: spark-job
description: Structure of a simple, testable Spark 3 batch job in Java 17 - thin Main, pure transformation class, explicit schema, idempotent partitioned write - plus its unit test on a local SparkSession and an Oozie workflow sanity test. Use when adding or changing a Spark job.
---

<!--
НАВИГАЦИЯ
Что это: stack-skill пресета java-bigdata-spark. Копируется в .claude/skills/ командой /swarm-init.
Используется architect (структура джобы, датасеты) и developer (реализация + тесты), указан в STACK.md §9.
Принцип: максимально просто. Не добавлять слоёв сверх показанного.
-->

# Simple, testable Spark job

## 1. Schema — `libs/<lib>` (plain Java constants, shared by producer and consumers)
```java
public final class OrderSchema {
    public static final String SHOP_ID = "shop_id";
    public static final String ORDER_DATE = "order_date";
    public static final String AMOUNT_CENTS = "amount_cents";

    public static final StructType SCHEMA = new StructType()
            .add(SHOP_ID, DataTypes.StringType, false)
            .add(ORDER_DATE, DataTypes.DateType, false)
            .add(AMOUNT_CENTS, DataTypes.LongType, false);

    private OrderSchema() {
    }
}
```
(`libs` holding `StructType` needs Spark as `compileOnly` there; if `libs` must stay Spark-free, keep only column-name constants in `libs` and the `StructType` in the job.)

## 2. Pure transformation — `jobs/<job>`
```java
public final class DailyRevenueTransformation {
    public static final String REVENUE_CENTS = "revenue_cents";
    public static final String BUSINESS_DATE = "business_date";

    private DailyRevenueTransformation() {
    }

    public static Dataset<Row> apply(Dataset<Row> orders, LocalDate businessDate) {
        Column date = lit(Date.valueOf(businessDate));
        return orders
                .filter(col(OrderSchema.ORDER_DATE).equalTo(date))
                .groupBy(col(OrderSchema.SHOP_ID))
                .agg(sum(col(OrderSchema.AMOUNT_CENTS)).alias(REVENUE_CENTS))
                .withColumn(BUSINESS_DATE, date);
    }
}
```

## 3. Thin Main — config, session, read, transform, write
```java
public final class DailyRevenueJob {

    private DailyRevenueJob() {
    }

    public static void main(String[] args) {
        JobConfig config = JobConfig.fromArgs(args);          // record: inputPath, outputPath, businessDate
        SparkSession spark = SparkSession.builder()
                .appName("daily-revenue")
                .config("spark.sql.sources.partitionOverwriteMode", "dynamic")
                .getOrCreate();
        try {
            run(spark, config);
        } finally {
            spark.stop();
        }
    }

    static void run(SparkSession spark, JobConfig config) {
        Dataset<Row> orders = spark.read().schema(OrderSchema.SCHEMA).parquet(config.inputPath());
        DailyRevenueTransformation.apply(orders, config.businessDate())
                .write()
                .mode(SaveMode.Overwrite)                       // + dynamic mode = rerun-safe per date partition
                .partitionBy(DailyRevenueTransformation.BUSINESS_DATE)
                .parquet(config.outputPath());
    }
}
```
Master, executors and memory come from `spark-submit` / Oozie, never from code.

## 4. Unit test — local SparkSession, small explicit data, order-independent asserts
```java
class DailyRevenueTransformationTest {

    private static SparkSession spark;

    @BeforeAll
    static void startSpark() {
        spark = SparkSession.builder()
                .master("local[2]")
                .appName("test")
                .config("spark.ui.enabled", "false")
                .config("spark.sql.shuffle.partitions", "2")
                .getOrCreate();
    }

    @AfterAll
    static void stopSpark() {
        spark.stop();
    }

    @Test
    void sumsRevenuePerShopOnlyForBusinessDate() {
        Dataset<Row> orders = spark.createDataFrame(List.of(
                RowFactory.create("s1", Date.valueOf("2024-01-01"), 1000L),
                RowFactory.create("s1", Date.valueOf("2024-01-01"), 500L),
                RowFactory.create("s2", Date.valueOf("2024-01-01"), 200L),
                RowFactory.create("s1", Date.valueOf("2024-01-02"), 9999L)), OrderSchema.SCHEMA);

        List<Row> result = DailyRevenueTransformation.apply(orders, LocalDate.of(2024, 1, 1)).collectAsList();

        assertThat(result)
                .extracting(r -> r.getAs(OrderSchema.SHOP_ID), r -> r.getAs(DailyRevenueTransformation.REVENUE_CENTS))
                .containsExactlyInAnyOrder(tuple("s1", 1500L), tuple("s2", 200L));
    }

    @Test
    void returnsEmptyForDateWithoutOrders() {
        Dataset<Row> orders = spark.createDataFrame(List.of(), OrderSchema.SCHEMA);

        assertThat(DailyRevenueTransformation.apply(orders, LocalDate.of(2024, 1, 1)).isEmpty()).isTrue();
    }
}
```
Also cover: duplicates, nulls in nullable columns, boundary dates. For `run(...)`: one test with `@TempDir` input/output that writes twice for the same date and asserts the result did not double (idempotency).
Gradle test JVM flags for Java 17: `templates/spark-test-jvm.gradle.kts` of the preset (already applied by `/swarm-init`).

## 5. Oozie workflow sanity test (simple, no cluster)
For each `oozie/<wf>/workflow.xml`: parse as XML (well-formed), collect `${name}` placeholders, and assert every non-EL placeholder is defined in each `job-<env>.properties`; assert the workflow has a `<kill>` node and every `<action>` has an `<error to=…>` transition. Runs in `./gradlew check`.
