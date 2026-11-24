---
name: reactive-solace-consumer
description: Pattern for an idempotent Solace event consumer and a transactional-outbox publisher in a reactive (Reactor/R2DBC/MariaDB) hexagonal Spring Boot service. Use when adding or changing event consumption or publication.
---

<!--
НАВИГАЦИЯ
Что это: stack-skill пресета java-spring-microservices. Копируется в .claude/skills/ командой /swarm-init.
Используется architect (контракты событий) и developer (реализация), указан в STACK.md §9.
Перед использованием сверить API Solace binder/starter с версией Spring Boot проекта.
-->

# Idempotent Solace consumer + outbox publisher (reactive, hexagonal)

## 1. Event contract — `application.port` level, versioned record
```java
package com.company.orders.application.port.event;

/** OrderPlaced event, topic {@code shop/orders/order-placed/v1}. */
public record OrderPlacedV1(UUID eventId, UUID orderId, UUID customerId, Instant occurredAt) {
}
```
Topic naming: `<domain>/<service>/<event>/v<N>`. Breaking change → `v<N+1>` topic, old one kept during the deprecation period.

## 2. Consumer adapter — `adapter.in.messaging`
Spring Cloud Stream functional binding. The binder invokes the consumer on its own thread (not a Netty event loop),
and the message must be acknowledged only after processing — this is the **single documented place where `.block(timeout)` is allowed**.
If the binder version in use supports reactive functions with per-message ack, prefer that and remove the block.
```java
@Configuration
@RequiredArgsConstructor
class OrderPlacedConsumerConfig {

    private static final Duration PROCESSING_TIMEOUT = Duration.ofSeconds(30);

    private final HandleOrderPlacedUseCase useCase;   // application.port.in

    @Bean
    Consumer<Message<OrderPlacedV1>> orderPlaced() {
        return message -> useCase.handle(message.getPayload())
                .timeout(PROCESSING_TIMEOUT)
                .block(); // binder boundary: ack after successful completion, exception -> redelivery -> DMQ
    }
}
```
`application.yml` (bindings, max redelivery and DMQ are configured on the queue / binder):
```yaml
spring.cloud.function.definition: orderPlaced
spring.cloud.stream.bindings.orderPlaced-in-0:
  destination: shop/orders/order-placed/v1
  group: billing                      # durable queue per consuming service
```

## 3. Idempotent use case — `application.service`
```java
@Service
@RequiredArgsConstructor
class HandleOrderPlacedService implements HandleOrderPlacedUseCase {

    private final ProcessedMessagePort processedMessages;   // application.port.out
    private final InvoicePort invoices;                     // application.port.out
    private final TransactionalOperator tx;

    @Override
    public Mono<Void> handle(OrderPlacedV1 event) {
        return processedMessages.markProcessed(event.eventId())         // false if already processed
                .flatMap(firstTime -> firstTime
                        ? invoices.createFor(event.orderId(), event.customerId())
                        : Mono.empty())
                .as(tx::transactional)                                  // dedupe + state change in one transaction
                .then();
    }
}
```

## 4. Dedupe adapter — `adapter.out.persistence` (MariaDB, R2DBC)
```java
@Repository
@RequiredArgsConstructor
class ProcessedMessageR2dbcAdapter implements ProcessedMessagePort {

    private final DatabaseClient db;

    @Override
    public Mono<Boolean> markProcessed(UUID messageId) {
        return db.sql("INSERT IGNORE INTO bil_processed_message (message_id, processed_at) VALUES (:id, :at)")
                .bind("id", messageId.toString())
                .bind("at", Instant.now())
                .fetch().rowsUpdated()
                .map(rows -> rows == 1);
    }
}
```
Flyway: `bil_processed_message(message_id VARCHAR(36) PRIMARY KEY, processed_at TIMESTAMP(6) NOT NULL)` + a retention job.

## 5. Publishing — transactional outbox
1. Use case writes the state change **and** an outbox row (`<svc>_outbox_event`: id, topic, payload JSON, created_at, published_at NULL) in one `TransactionalOperator` transaction.
2. Outbox relay (`adapter.out.messaging`) polls unpublished rows on a schedule, sends via `StreamBridge.send(topic, payload)`, then marks `published_at`. Delivery is at-least-once → consumers must be idempotent (section 3).
3. Never call Solace inside the DB transaction.

## 6. Tests (TDD order)
1. `HandleOrderPlacedServiceTest` — unit, mocks for ports, `StepVerifier`: first delivery creates the invoice; duplicate delivery does nothing; port error propagates (no ack).
2. `ProcessedMessageR2dbcAdapterIT` — Testcontainers MariaDB + Flyway: second insert returns `false`.
3. `OrderPlacedConsumerIT` — Testcontainers Solace (`org.testcontainers:solace`): publish the same message twice → one invoice; failing handler → message ends up in DMQ after max redelivery.
