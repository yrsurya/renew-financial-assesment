# Architecture Decisions

This document captures the main platform decisions behind the assessment response and supplemental examples.

## 1. Keep Per-Service IAM Boundaries

Decision: keep one IAM role per service rather than creating a shared role for all services.

Why: the services may share similar IAM actions, but they should not share the same resources. `payment-processor` should read `payment-processor/*` secrets; `notification-sender` should read `notification-sender/*` secrets. Per-service identities reduce blast radius, improve CloudTrail attribution, and make revocation/rotation safer during an incident.

Implementation pattern:

- Generate service roles through a shared Terraform module.
- Standardize naming: `{service-name}-{environment}-{identity-type}`.
- Standardize tags: `Service`, `Environment`, `Owner`, `BusinessCriticality`, `DataClassification`, `ManagedBy`.
- Allow narrow service-specific extras through module inputs.

## 2. Use IRSA Now, Evaluate EKS Pod Identity

Decision: use correctly scoped IRSA as the baseline, but evaluate EKS Pod Identity for new or migrated services.

Why: IRSA is mature and secure when the trust policy includes `aud` and `sub` conditions. EKS Pod Identity can simplify trust policies and make service-account associations easier to manage at scale, but it requires the Pod Identity Agent and an intentional rollout plan.

Trade-off:

- IRSA: familiar, OIDC-based, cluster-specific trust policy.
- Pod Identity: simpler role trust with `pods.eks.amazonaws.com`, association managed by EKS, newer operational path.

## 3. Standardize Secret Sources and Delivery

Decision: use AWS Secrets Manager for credentials and SSM Parameter Store for service configuration by default.

Why: Secrets Manager is a better fit for sensitive credentials, rotation, and audit workflows. SSM Parameter Store is simple and cost-effective for lower-sensitivity config and service-scoped parameters.

Delivery options:

- External Secrets Operator for Rails apps that expect env vars or Kubernetes Secrets.
- Secrets Store CSI Driver when avoiding long-lived Kubernetes Secret copies is more important.
- Vault only when the organization already has mature Vault operations or needs dynamic/multi-cloud secrets beyond AWS-native coverage.

## 4. Shift Security Left

Decision: automate repeatable security checks before PR review.

Why: humans should focus on service-specific design, blast radius, and operational trade-offs. Tooling should catch hardcoded secrets, wildcard IAM, missing encryption, unsafe Kubernetes settings, and policy drift early.

Controls:

- BetterLeaks for secret scanning against files and git history.
- Checkov for Terraform/Kubernetes misconfiguration scanning.
- OPA/Conftest or Terraform Cloud policy checks for Terraform plans.
- Kyverno/Gatekeeper for Kubernetes admission controls.
- Prisma Cloud or Wiz when available for broader cloud risk context and exception tracking.

## 5. Size Payment Processor for Durability First

Decision: production sizing favors database durability, recoverability, and worker continuity before cost minimization.

Why: `payment-processor` stores financial records and handles payment/disbursement flows. Losing records, duplicating payments, or creating inconsistent balances is materially worse than over-provisioning modestly at launch.

Production choices:

- Multi-AZ RDS.
- Encryption enabled.
- Final snapshots on destroy.
- Longer backup retention.
- Performance Insights.
- Multiple app and worker replicas.
- Redis failover for transaction-adjacent workflow state.

## 6. Right-Size With Observability

Decision: treat initial sizes as launch assumptions, not permanent truth.

Why: payment traffic has known peaks on the 1st and 15th, but real utilization should drive tuning after launch.

Signals to watch:

- Request rate, latency, and error rate.
- Worker queue depth and event age.
- Retry and dead-letter counts.
- DB CPU, memory, IOPS, connections, lock waits.
- Redis CPU, memory, evictions, and errors.
- Pod CPU/memory, restarts, and throttling.
- Cost by service and environment.

## 7. Use KEDA for Worker Backlog

Decision: use KEDA for payment worker autoscaling where event backlog is the better signal.

Why: CPU-based HPA often misses the real pressure in async payment processing. Queue depth, event age, retry rate, or CloudWatch/custom backlog metrics are better signals for worker capacity.

Guardrails:

- Keep minimum replicas for availability.
- Set maximum replicas to protect the database and payment providers.
- Use gradual scale-down.
- Alert when backlog grows at max replicas.
- Keep idempotency and downstream throttling controls in the application.

## 8. Use Istio Explicitly for Payment Paths

Decision: make Istio part of production readiness for `payment-processor`.

Why: a payment service benefits from explicit service-to-service boundaries and clear dependency behavior.

Controls:

- Strict mTLS.
- Service-account-level `AuthorizationPolicy`.
- Conservative timeouts.
- Carefully bounded retries.
- Connection-pool limits.
- Outlier detection.
- Mesh telemetry for dependency latency and errors.

