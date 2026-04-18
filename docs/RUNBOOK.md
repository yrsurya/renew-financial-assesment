# Payment Processor Runbook

This runbook describes how I would operate the `payment-processor` service after launch.

## Service Context

`payment-processor` handles loan payment processing and disbursement. It receives payment events asynchronously through background workers and has predictable peak traffic on the 1st and 15th of each month.

The main operational goals are:

- avoid missed or duplicate payments
- keep payment event lag within SLO
- preserve database durability and recoverability
- protect downstream payment providers from overload
- stay cost-aware while keeping enough peak headroom

## Key Dashboards

Service dashboard:

- request rate
- p50/p95/p99 latency
- 4xx/5xx rate
- dependency error rate
- Istio upstream/downstream latency
- retry rate

Worker dashboard:

- payment event queue depth
- oldest event age
- processing throughput
- failed job count
- retry count
- dead-letter queue depth
- worker pod count
- worker restarts

Database dashboard:

- CPU and memory
- connection count
- IOPS and disk queue depth
- free storage
- lock waits and deadlocks
- slow queries
- replication/failover status

Redis dashboard:

- CPU and memory
- evictions
- connection count
- cache hit/miss ratio if applicable
- failover events

Cost dashboard:

- daily service cost
- RDS, Redis, EKS, and observability cost by service
- utilization versus provisioned capacity
- due-date spike cost compared to baseline

## Alerts

Page immediately:

- payment event age above SLO
- dead-letter queue depth greater than zero for payment events
- sustained payment failure rate above threshold
- database unavailable or failover in progress
- RDS storage exhaustion risk
- worker backlog growing while at max replicas
- payment provider errors above threshold

Ticket or warning:

- pod restart rate elevated
- CPU/memory throttling sustained
- Redis evictions
- DB connections above expected range
- cost anomaly for the service
- KEDA scaler unable to read metrics

## 1st and 15th Readiness

Before known payment peak windows:

1. Confirm dashboards are healthy.
2. Confirm worker queue depth is near baseline.
3. Confirm no open payment-provider incidents.
4. Confirm KEDA/HPA settings and max replica limits.
5. Confirm RDS connections and storage headroom.
6. Confirm Redis memory and failover health.
7. Confirm BetterLeaks/IaC scans are clean for pending deploys.
8. Avoid risky schema or infrastructure changes unless needed for mitigation.

During peak:

1. Watch payment event age and queue depth.
2. Watch DB connections, lock waits, IOPS, and slow queries.
3. Watch payment provider latency/errors.
4. Avoid manual scaling beyond max limits unless the database and providers have headroom.

After peak:

1. Confirm backlog returns to normal.
2. Review actual utilization versus provisioned capacity.
3. Right-size requests, limits, replicas, and instance classes if needed.
4. Capture any tuning changes as code.

## Worker Backlog Response

If queue depth or event age rises:

1. Check whether workers are healthy and processing events.
2. Check KEDA scaler status and metrics availability.
3. Check worker pod CPU/memory and throttling.
4. Check DB connections, lock waits, and payment provider errors.
5. If dependencies are healthy, increase worker max replicas temporarily.
6. If DB or provider saturation is present, do not scale blindly; throttle intake or reduce concurrency.
7. If messages are failing repeatedly, inspect retry reasons and dead-letter queue entries.

## Duplicate Payment Guardrails

Before increasing retries or worker concurrency:

- confirm idempotency keys are enforced
- confirm database uniqueness constraints exist for payment attempts where appropriate
- confirm provider requests are idempotent or safely deduplicated
- confirm retry policy does not retry non-idempotent failures blindly

## Secret Rotation

For database or provider credential rotation:

1. Create or update the secret in AWS Secrets Manager.
2. Confirm the service IAM role can read only the expected secret path.
3. Confirm ESO or Secrets Store CSI refresh behavior.
4. Roll or restart pods if the application does not reload secrets dynamically.
5. Verify new connections use the rotated credential.
6. Revoke the old credential after validation.
7. Confirm BetterLeaks and audit logs do not show credential exposure.

## Rollback

For app deploys:

1. Roll back to the previous immutable image tag.
2. Watch worker event age and failed-payment rate.
3. Confirm database migrations are backward-compatible before rollback.

For infrastructure:

1. Prefer forward fixes for production database changes.
2. Avoid destructive Terraform operations.
3. Confirm final snapshots and backups before any risky database action.
4. Use Terraform plan review and policy checks before applying rollback changes.

