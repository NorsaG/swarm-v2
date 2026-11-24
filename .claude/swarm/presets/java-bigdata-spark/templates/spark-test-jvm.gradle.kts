// НАВИГАЦИЯ
// Что это: настройки Gradle для модулей jobs/* пресета java-bigdata-spark (Kotlin DSL; для Groovy — перевести).
// Зачем: Spark 3 на Java 17 требует --add-opens; Spark-зависимости приходят с кластера (compileOnly), но нужны в тестах.
// Куда: в build.gradle.kts каждого модуля jobs/* (или в convention-плагин buildSrc).

java {
    toolchain { languageVersion.set(JavaLanguageVersion.of(17)) }
}

val sparkVersion: String by project      // gradle.properties: sparkVersion=3.x.y (match the cluster)
val scalaBinary: String by project       // gradle.properties: scalaBinary=2.12 or 2.13 (match the cluster)

dependencies {
    compileOnly("org.apache.spark:spark-sql_$scalaBinary:$sparkVersion")
    testImplementation("org.apache.spark:spark-sql_$scalaBinary:$sparkVersion")

    testImplementation(platform("org.junit:junit-bom:5.+"))   // pin a concrete version in a real build
    testImplementation("org.junit.jupiter:junit-jupiter")
    testImplementation("org.assertj:assertj-core:3.+")         // pin a concrete version in a real build
    testRuntimeOnly("org.junit.platform:junit-platform-launcher")
}

tasks.test {
    useJUnitPlatform()
    maxHeapSize = "2g"
    maxParallelForks = 1                  // one local SparkSession per JVM
    jvmArgs(
        "--add-opens=java.base/java.lang=ALL-UNNAMED",
        "--add-opens=java.base/java.lang.invoke=ALL-UNNAMED",
        "--add-opens=java.base/java.lang.reflect=ALL-UNNAMED",
        "--add-opens=java.base/java.io=ALL-UNNAMED",
        "--add-opens=java.base/java.net=ALL-UNNAMED",
        "--add-opens=java.base/java.nio=ALL-UNNAMED",
        "--add-opens=java.base/java.util=ALL-UNNAMED",
        "--add-opens=java.base/java.util.concurrent=ALL-UNNAMED",
        "--add-opens=java.base/java.util.concurrent.atomic=ALL-UNNAMED",
        "--add-opens=java.base/sun.nio.ch=ALL-UNNAMED",
        "--add-opens=java.base/sun.nio.cs=ALL-UNNAMED",
        "--add-opens=java.base/sun.security.action=ALL-UNNAMED",
        "--add-opens=java.base/sun.util.calendar=ALL-UNNAMED"
    )
}

// Fat jar for spark-submit: use the Shadow plugin (com.gradleup.shadow) with Spark/Hadoop excluded
// (they are compileOnly, so not packaged). Relocate conflicting libs only if a real conflict appears.
