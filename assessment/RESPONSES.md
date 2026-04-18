# Assessment Responses

---

## Section 1: Code Review (~15 min)

Review the code in `review/pull_request.tf`. A teammate has submitted it as a PR to deploy a new Rails service to EKS. Write your feedback as you would in a real GitHub PR review.

For each issue: **what's wrong**, **why it matters**, and **what you'd suggest instead**.

**Your review:**

Hey, appreciate the PR. The structure is on the right track, but there are a few things here I would want addressed before this merges. Some are blocking because they affect credential exposure, account blast radius, and whether IRSA works at all.

Supplemental implementation examples:

- `supplemental/section1-fixed-pr/fixed_pull_request.tf`
- `supplemental/section1-platform-options/`

### Blocking issues

1. **Hardcoded credentials in `DATABASE_URL`**

   `DATABASE_URL` includes `admin:password123` directly in the deployment, and `REDIS_URL` is also hardcoded.

   Why it matters: the password and endpoints will be stored in source control, Terraform state, plan output, Kubernetes deployment history, and pod specs. Anyone with read access to Terraform Cloud state or the cluster can recover the credential. If this ever lands in a public repository or a broader internal fork, we are rotating under pressure.

   Suggested change: store the connection string or credentials in AWS Secrets Manager or SSM Parameter Store and inject them with External Secrets Operator, Secrets Store CSI, or a Kubernetes Secret populated from AWS. Since we are already provisioning IRSA, the pod should use its own identity to read only `my-service` secrets. Also avoid the shared `admin` database user; use a service-specific database user with only the permissions the app needs.

2. **Wildcard IAM permissions grant account-wide access**

   The policy grants `ssm:*`, `secretsmanager:*`, `kms:*`, and `s3:*` on `*`.

   Why it matters: this completely defeats the purpose of IRSA. A compromised pod could read or modify any parameter, read or delete secrets for other services, decrypt any KMS-protected data the key policy permits, and access all S3 buckets in the account. A Rails dependency vulnerability, SSRF issue, or bad deploy would become an account-wide secrets incident.

   Suggested change: grant only the actions the application needs, scoped to service-specific resources:

   ```hcl
   {
     Effect   = "Allow"
     Action   = ["ssm:GetParameter", "ssm:GetParameters", "ssm:GetParametersByPath"]
     Resource = "arn:aws:ssm:${var.region}:${var.account_id}:parameter/my-service/*"
   },
   {
     Effect   = "Allow"
     Action   = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"]
     Resource = "arn:aws:secretsmanager:${var.region}:${var.account_id}:secret:my-service/*"
   },
   {
     Effect   = "Allow"
     Action   = ["kms:Decrypt"]
     Resource = var.service_secrets_kms_key_arn
   }
   ```

   Drop the `s3:*` block unless there is a documented bucket requirement. If S3 is needed, scope it to the specific bucket and minimal actions such as `s3:GetObject` or `s3:PutObject`.

3. **IRSA trust policy is not scoped to a Kubernetes service account**

   The role trust policy allows the EKS OIDC provider to call `sts:AssumeRoleWithWebIdentity`, but it does not restrict the token by `sub` or `aud`.

   Why it matters: without conditions such as `system:serviceaccount:<namespace>:<service-account>` and `sts.amazonaws.com`, any service account token from the cluster's OIDC provider could potentially assume this role. That turns a service-specific role into a cluster-wide credential target.

   Suggested change: add conditions to the assume role policy:

   - `StringEquals` on `<oidc-provider>:aud = sts.amazonaws.com`
   - `StringEquals` on `<oidc-provider>:sub = system:serviceaccount:services:my-service`

4. **The deployment is not actually wired to IRSA correctly**

   `service_account_name = aws_iam_role.service_role.name` is not valid placement for a Kubernetes Deployment, and an IAM role name is not a Kubernetes service account.

   Why it matters: IRSA will not work. The pod may use a service account that does not exist or is not annotated, fall back to the default service account, or use node-level credentials depending on the cluster setup.

   Suggested change: create a `kubernetes_service_account` in the service namespace, annotate it with `eks.amazonaws.com/role-arn = aws_iam_role.service_role.arn`, and set `spec.template.spec.service_account_name` to that Kubernetes service account name.

5. **Using the `default` namespace is too broad**

   The service is deployed to `namespace = "default"`.

   Why it matters: the default namespace tends to collect unrelated workloads, makes RBAC/network policy boundaries harder to reason about, and increases the chance of accidental access between services.

   Suggested change: deploy to the team's service namespace, for example `services`, or a dedicated namespace if that is the established pattern. Bind IAM trust and Kubernetes RBAC to that namespace.

6. **The image tag uses `latest`**

   The deployment references `myservice:latest`.

   Why it matters: `latest` is not reproducible. A rollback, audit, or incident investigation cannot easily prove which artifact was running. Kubernetes also may not pull what we expect depending on image pull policy and node cache state.

   Suggested change: deploy immutable image tags, preferably a git SHA or release version, and promote the same digest through environments.

### Important follow-ups

7. **No resource requests, limits, probes, or rollout controls**

   The container does not define CPU/memory requests and limits, readiness/liveness/startup probes, or deployment strategy settings.

   Why it matters: without requests, the scheduler cannot place pods reliably. Without readiness probes, traffic can route to pods before Rails is ready. Without liveness/startup probes, stuck boot or deadlocked app processes may not recover cleanly.

   Suggested change: add Rails health endpoints and configure probes; set requests/limits based on expected traffic; define a rolling update strategy with `max_unavailable = 0` for user-facing services if availability matters.

8. **Redis URL is hardcoded and unencrypted/auth is unclear**

   `REDIS_URL` is embedded directly and uses `redis://`.

   Why it matters: the endpoint will live in Terraform state and Kubernetes pod specs, and the URL does not indicate TLS or auth. For session, cache, or job data, Redis should not be treated as an unauthenticated internal detail.

   Suggested change: source Redis config from the same secret/config mechanism as the database. Use TLS/auth if supported by the platform baseline.

9. **Role and policy names are generic**

   `eks-service-role` and `service-access` are not service/environment-specific.

   Why it matters: this will collide with other services or environments and makes CloudTrail/IAM debugging harder.

   Suggested change: include service and environment in names, for example `my-service-prod-irsa` and `my-service-prod-access`.

10. **The ECR repository name is inconsistent**

    The service is named `my-service`, but the image path uses `myservice`.

    Why it matters: this may be a typo that causes deploy failures, or it may point at an unintended image.

    Suggested change: use the established repository naming convention and make the image tag/digest an input from the release pipeline.

Overall, the critical items are the hardcoded credentials, the wildcard IAM permissions, and the broken IRSA trust policy. Happy to pair on any of these if useful.

### Longer-term platform improvements

If I had more time, I would also evaluate whether new services should use EKS Pod Identity instead of IRSA. I would not block this PR on that migration, because IRSA is still a valid pattern, but Pod Identity is newer and can be easier to operate at scale.

**IRSA today:** the IAM role trust policy is tied to the cluster's OIDC provider and the Kubernetes service account `sub` claim. That is secure when done correctly, but every cluster has its own OIDC provider, so role reuse across clusters is awkward and the trust policy must be carefully templated.

**EKS Pod Identity option:** the IAM role trusts the EKS service principal `pods.eks.amazonaws.com`, and the service-account mapping is managed through an EKS Pod Identity association. The main benefits are simpler trust policies, cleaner separation between IAM permissions and Kubernetes associations, and easier reuse of a role pattern across clusters. The trade-offs are that the cluster needs the EKS Pod Identity Agent add-on, workloads need supported AWS SDK credential providers, and this is a newer operational path than IRSA, so I would roll it out service-by-service with clear rollback.

I would also modularize identity creation rather than asking every service team to hand-write IAM:

- A shared Terraform module can accept `service_name`, `namespace`, `service_account`, baseline secret paths, KMS keys, event buses, and optional extra statements.
- The same module can support either `identity_mode = "irsa"` or `identity_mode = "pod_identity"` so we can migrate without changing the service-facing interface.
- For Kubernetes-native platform teams, Crossplane or AWS Controllers for Kubernetes could manage IAM Role/Policy resources from custom resources. I would use that only with strong guardrails because the controller itself needs IAM power to create IAM resources.
- Kyverno admission policies can block risky ACK/Crossplane IAM custom resources before they reach AWS, for example policies with `Action = "*"` or unapproved `Resource = "*"`.
- OPA/Conftest or Terraform Cloud policy checks should enforce the same controls for Terraform-managed IAM plans.

The goal is an opinionated platform interface: service teams request the access they need, the platform generates the baseline role/policy, and policy-as-code prevents accidental privilege escalation.

For the hardcoded `DATABASE_URL` issue specifically, I would standardize the secret-management path instead of leaving each service to decide. The three realistic options I would consider are:

| Option | Where I would use it | Trade-offs |
| --- | --- | --- |
| AWS Secrets Manager | Database URLs, third-party API keys, payment gateway credentials, and anything needing rotation/audit semantics | Best AWS-native fit for sensitive app secrets and rotation, but higher cost than SSM Parameter Store |
| SSM Parameter Store | Non-secret config and lower-sensitivity encrypted parameters under service paths like `/my-service/*` | Simple and inexpensive, works well with IRSA/Pod Identity, but rotation/versioning workflows are less purpose-built than Secrets Manager |
| Vault | Multi-cloud secrets, dynamic credentials, strict centralized secret brokering, or environments where teams already operate Vault well | Very powerful, but it adds operational ownership: HA, unseal/auto-unseal, upgrades, auth methods, policies, and incident procedures |

For this EKS/AWS environment, my default would be AWS Secrets Manager for credentials and SSM Parameter Store for service config, consumed through either Secrets Store CSI Driver or External Secrets Operator using the pod's per-service IAM role. I would choose Vault only if the organization already has mature Vault operations or needs dynamic secrets that AWS-native services do not cover cleanly.

For Kubernetes delivery, I would evaluate both:

| Delivery pattern | Where I would use it | Trade-offs |
| --- | --- | --- |
| Secrets Store CSI Driver | Apps that can read mounted files, or teams that want secrets fetched at pod runtime without making Kubernetes Secrets the primary interface | Reduces long-lived Kubernetes Secret copies, but some apps need env vars and rotation behavior must be tested carefully |
| External Secrets Operator (ESO) | Apps expecting normal Kubernetes Secrets or env vars, and teams that want a clean Kubernetes-native sync model from AWS Secrets Manager/SSM/Vault | Very developer-friendly and GitOps-friendly, but it creates Kubernetes Secrets, so RBAC, etcd encryption, namespace boundaries, and refresh intervals matter |

In practice, I would often standardize on ESO for Rails apps because `envFrom.secretRef` is simple and familiar, while still keeping the source of truth in AWS Secrets Manager or SSM. For the most sensitive secrets, or where avoiding synced Kubernetes Secrets is a hard requirement, I would lean toward Secrets Store CSI.

I would also push these checks earlier in the delivery process so PR review is not the first place we discover basic security issues. A shift-left approach would include:

- OPA/Conftest or Terraform Cloud policy checks on Terraform plan JSON to reject wildcard IAM actions/resources, unscoped IRSA trust policies, disabled encryption, or production databases with `skip_final_snapshot = true`.
- Checkov in CI for Terraform and Kubernetes manifests to catch common misconfigurations before a human reviewer spends time on them.
- BetterLeaks or a similar secrets scanner in CI and pre-commit to catch hardcoded credentials, API keys, and tokens before they reach review. I would scan both current files and git history, publish SARIF where supported, and keep any allowlists narrow, owned, and time-bound.
- Prisma Cloud or Wiz IaC scanning, if already part of the security stack, to centralize findings, map misconfigurations to cloud risk context, and track exceptions with owners and expiration dates.
- Kyverno or Gatekeeper in the cluster as a runtime/admission backstop, so even if a bad manifest bypasses CI, the API server can reject privileged pods, missing resource limits, unsafe service account annotations, or ACK/Crossplane IAM resources with broad policies.

Those tools do not replace engineering review, but they make review time higher leverage. Humans can focus on service-specific design decisions and incident blast radius while automation catches repeatable mistakes consistently.

---

## Section 2: Design Question (~15 min)

Each Rails service gets its own IAM role via IRSA (IAM Roles for Service Accounts), scoped to a service-specific secrets path:

```
arn:aws:ssm:{region}:{account}:parameter/{service-name}/*
```

A developer asks: *"Can we just create one shared IAM role for all services? They all need the same permissions — SSM, Secrets Manager, KMS decrypt, and EventBridge PutEvents. Separate roles are a maintenance burden."*

**Question**: Write your response. Address:
- Why you would or would not adopt a shared role
- If you reject it, propose a **practical alternative** that reduces overhead without removing the security boundary
- Describe a **concrete scenario** where per-service roles prevent a real incident

**Your response:**

I would not adopt one shared IAM role for all services.

Supplemental implementation examples: `supplemental/section2-irsa-module/` and `supplemental/section2-irsa-usage/example.tf`.

I agree with the developer that the maintenance concern is legitimate. I would push back on the shared role, though, because this is not just textbook least privilege. The reason we scope each IRSA role to `parameter/{service-name}/*` is blast radius control: this pod can read only this service's secrets and publish only the events it owns.

The "same permissions" framing is also only half true. The action set may be similar across services: SSM read, Secrets Manager read, KMS decrypt, and EventBridge `PutEvents`. But the resources are different: different SSM paths, different Secrets Manager prefixes, potentially different KMS keys, and sometimes different event buses. A shared role either means `Resource = "*"`, which is too broad, or one giant role containing every service's resource ARNs, which is arguably harder to maintain and harder to audit.

The practical alternative I would use is to centralize the pattern, not collapse the isolation. A reusable Terraform module or `for_each` pattern can create one role per service from a common policy template. Adding a service becomes a small data entry rather than hand-written IAM JSON:

```hcl
services = {
  payment_processor = {
    ssm_path          = "/payment-processor/*"
    secrets_path      = "payment-processor/*"
    event_bus_arns    = [module.events.bus_arn]
    kms_key_arns      = [module.service_secrets_kms.key_arn]
    service_account   = "payment-processor"
    namespace         = "services"
  }
}
```

Then Terraform generates consistent IRSA roles, trust policies, and least-privilege permissions per service. That reduces overhead while preserving separate CloudTrail identities, revocation boundaries, and service-specific secret paths. We can also allow additive extra permissions as optional module inputs for services that need something beyond the baseline, such as a specific S3 bucket or SQS queue.

I would also make naming and metadata part of the standard, not an afterthought. A convention like `{service-name}-{environment}-{identity-type}` for IAM roles, `{service-name}/{secret-name}` for Secrets Manager, and `/services/{service-name}/{key}` for SSM paths makes automation much easier. It also makes CloudTrail, IAM Access Analyzer, cost allocation, incident response, and ownership lookup less dependent on tribal knowledge.

This is also informed by work I was part of at Warner Bros. Discovery, similar to the standardization story Tom Leaman described in [The Frugal Architect](https://thefrugalarchitect.com/architects/tom-leaman-warner-bros-discovery.html). Inconsistent naming, tags, and schemas made it harder to map vulnerability findings, ownership, repositories, costs, and operational signals back to the right systems. The Operational Metadata approach standardized labels and tags across repositories, cloud resources, and Kubernetes workloads, which gave teams a dynamic inventory and better foundations for automation and cost/operational visibility. I would apply the same principle here: every service identity should carry standard tags such as `Service`, `Environment`, `Owner`, `BusinessCriticality`, `DataClassification`, and `ManagedBy = Terraform`.

That standardization helps the shared module do more than create IAM. It lets us generate consistent dashboards, find all roles owned by a team, detect policies outside the expected naming pattern, automate rotation reviews, and answer "which service used this credential?" during an incident.

A concrete incident scenario: say `user-service` has an SSRF bug in a link-preview feature, and an attacker finds a way to make the pod use its AWS credentials. With a shared role, that pod can call `ssm:GetParametersByPath` against `payment-processor/*` and retrieve production database credentials or payment gateway secrets for a service it has no business touching. With per-service roles scoped to `user-service/*`, the SSRF still happens, but the attempt to read `payment-processor/*` fails with `AccessDenied`. CloudTrail also shows exactly which service role was used, and we can rotate or revoke that service's role without taking every service offline.

---

## Section 3: Service Deployment Rationale (~5 min of your 30)

Supplemental implementation examples: `supplemental/section3-payment-processor/dev.tf` and `supplemental/section3-payment-processor/prod.tf`.


**Your response for dev:**

```hcl
# Dev ──────────────────────────────────────────────────────────────────────

module "payment_processor" {
  source = "../modules/service-stack"

  service_name    = "payment-processor"
  vpc_id          = data.terraform_remote_state.network.outputs.vpc_id
  db_subnet_group = data.terraform_remote_state.network.outputs.db_subnet_group
  cluster_name    = data.terraform_remote_state.network.outputs.cluster_name
  namespace       = "services"

  # Database - enough room to exercise payment flows without prod cost.
  db_instance_class           = "db.t3.small"
  db_storage_gb               = 50
  db_max_storage_gb           = 100
  db_multi_az                 = false
  db_backup_days              = 7
  db_skip_final_snapshot      = true
  db_encryption               = true
  db_performance_insights     = false

  # Cache - single node is acceptable in dev.
  cache_node_type     = "cache.t3.micro"
  cache_cluster_mode  = false
  cache_snapshot_days = 0

  # App - two replicas catches basic service-to-service and rollout issues.
  app_replicas       = 2
  app_cpu_request    = "250m"
  app_memory_request = "512Mi"
  app_cpu_limit      = "500m"
  app_memory_limit   = "1Gi"

  # Workers - payment events arrive asynchronously, so exercise that path in dev.
  enable_workers        = true
  worker_replicas       = 1
  worker_cpu_request    = "250m"
  worker_memory_request = "512Mi"
  worker_cpu_limit      = "500m"
  worker_memory_limit   = "1Gi"
}
```

<!-- Write your answer above in HCL -->


**Your response for prod:**

```hcl
# Prod ──────────────────────────────────────────────────────────────────────

module "payment_processor" {
  source = "../modules/service-stack"

  service_name    = "payment-processor"
  vpc_id          = data.terraform_remote_state.network.outputs.vpc_id
  db_subnet_group = data.terraform_remote_state.network.outputs.db_subnet_group
  cluster_name    = data.terraform_remote_state.network.outputs.cluster_name
  namespace       = "services"

  # Database - payment records need durability, memory headroom, observability, and HA.
  db_instance_class           = "db.r6g.large"
  db_storage_gb               = 200
  db_max_storage_gb           = 1000
  db_multi_az                 = true
  db_backup_days              = 35
  db_skip_final_snapshot      = false
  db_encryption               = true
  db_performance_insights     = true

  # Cache - Redis should survive node failure for transaction-adjacent workflows.
  cache_node_type     = "cache.r6g.large"
  cache_cluster_mode  = true
  cache_snapshot_days = 7

  # App - multiple replicas support rolling deploys and due-date traffic spikes.
  app_replicas       = 4
  app_cpu_request    = "500m"
  app_memory_request = "1Gi"
  app_cpu_limit      = "1"
  app_memory_limit   = "2Gi"

  # Workers - async payment events are the critical path for processing.
  enable_workers        = true
  worker_replicas       = 4
  worker_cpu_request    = "500m"
  worker_memory_request = "1Gi"
  worker_cpu_limit      = "1"
  worker_memory_limit   = "2Gi"
}
```

<!-- Write your answer above in HCL -->

### Why did you choose these specific values for a payment service?

Payment processing is not a typical CRUD workload. It has two characteristics that drive the sizing: the cost of failure is high, and the traffic pattern is spiky but predictable. This service stores financial records, processes asynchronous payment events, and will see peak load on the 1st and 15th of each month.

For the database, `db_multi_az = true`, 35 days of backups, encryption, final snapshots, and Performance Insights matter because losing payment records or being unable to diagnose database saturation during a payment run is a business incident, not just an app bug. I chose an `r6g` class because Rails plus ActiveRecord and PostgreSQL payment workloads are often constrained by memory and working set size before raw CPU. I also chose larger initial and max storage because payment records and audit/history tables tend to grow steadily, and storage pressure during peak processing is avoidable.

For Redis, prod uses a larger memory-optimized node and cluster/failover mode because Redis may be used for queues, idempotency keys, locks, rate limits, payment status lookups, or short-lived workflow state. A single-node cache failure during payment processing could cause retries, duplicate work, or delayed disbursements depending on app behavior.

For the app and workers, prod has multiple replicas and higher requests/limits to absorb due-date spikes and allow rolling deploys without dropping capacity. Workers are enabled in both environments because async event handling is core behavior for this service, not an optional sidecar.

KEDA would help here for the worker deployment. CPU-based HPA is often a weak signal for payment processing because the real problem is usually backlog: queue depth, event age, retry count, or failed-event rate. KEDA can scale Kubernetes workloads from event sources such as AWS SQS, AWS CloudWatch, Kafka, cron schedules, and many other scalers, while working alongside the standard Horizontal Pod Autoscaler. For this service, I would scale workers based on payment-event queue depth or event age, and I would also use scheduled scaling around the 1st and 15th so capacity is warm before the known due-date spike arrives.

I would still keep guardrails: minimum replicas for availability, maximum replicas to protect the database and downstream payment providers, gradual scale-down to avoid draining too fast, and alerts when backlog grows even at max replicas. KEDA helps consume the queue faster, but it does not replace idempotency, rate limiting, database connection controls, or payment-provider throttling.

Because this platform uses Istio, I would also make the mesh part of the production readiness plan. For a payment service, I would want strict mTLS, explicit `AuthorizationPolicy` rules for which service accounts can call payment endpoints, conservative timeouts, carefully bounded retries, connection-pool limits, and outlier detection. The retry settings matter: retries are useful for transient network failures, but payment endpoints must be idempotent and should not blindly retry non-idempotent operations in a way that could create duplicate processing. I would also use Istio telemetry for service-to-service latency, error rate, and dependency visibility during the 1st/15th peaks.

I would not consider these numbers final forever. I would watch dev and prod through service dashboards after launch: request rate, latency, error rate, worker queue depth, retry rate, DB CPU/memory/connections/IOPS/lock waits, Redis CPU/memory/evictions, pod CPU/memory, restarts, and throttling. Based on that data, I would right-size requests, limits, replica counts, and database/cache classes while keeping deliberate breathing room for the 1st and 15th peaks. The goal is not to run everything as large as possible; it is to keep payment processing reliable while staying inside cost constraints.

### What's the most important difference between your dev and prod configs, and why?

The most important difference is prod database durability, especially `db_multi_az = true`.

Everything else, such as replica counts and instance sizes, is mostly about performance headroom. Multi-AZ is about correctness and availability under failure. For a financial transaction workload, the database is the source of truth. If app pods fail, we can replace them. If workers fall behind, we can catch up. But if the payment database is unavailable, corrupted, undersized, or destroyed without a recoverable snapshot, we risk missed payments, duplicate payments, bad customer balances, and audit/compliance problems. I would call out `db_skip_final_snapshot = false` as a close second because it prevents a destroy operation from deleting production payment records without a recovery point.

### What's missing that you'd add with more time?

- KEDA-based worker autoscaling using queue depth, event age, retry rate, or CloudWatch/custom metrics rather than CPU alone.
- Horizontal Pod Autoscalers for app deployments, with worker autoscaling handled by KEDA where event backlog is the better signal.
- Scheduled or predictive scaling ahead of the 1st and 15th peak windows, so capacity is already warm before due-date traffic arrives.
- PodDisruptionBudgets, topology spread constraints, and anti-affinity so replicas are actually distributed across nodes/AZs.
- Istio policies: strict mTLS, service-account-level authorization, conservative retries/timeouts, connection-pool limits, outlier detection, and dashboards for mesh traffic between payment dependencies.
- Explicit readiness/liveness/startup probes and graceful shutdown settings so workers do not abandon in-flight payment jobs during deploys.
- RDS Proxy to pool Rails and worker database connections during burst traffic and reduce the risk of connection exhaustion.
- Stronger database configuration: deletion protection, Enhanced Monitoring, point-in-time recovery validation, restore drills, parameter tuning, and read replica analysis if reporting workloads appear.
- Dead-letter queue and retry visibility for failed payment events, with alerts when DLQ depth is non-zero.
- Observability and alerts: payment event lag, failed payment rate, retry/dead-letter counts, DB connections, lock waits, Redis errors, and SLO-based paging.
- Cost-aware dashboards and alerts that track utilization against spend, so we can identify over-provisioning, under-provisioning, and unusual due-date spikes before they become either an outage or a surprise bill.
- Idempotency and duplicate-processing protections in the app design, especially around EventBridge retries and worker restarts.
- Secrets and IAM details: per-service IRSA, scoped KMS decrypt, service-specific SSM/Secrets Manager paths, and rotation strategy.
- Environment-specific load testing around the 1st and 15th traffic pattern before setting final replica counts.

---

## AI tools used (optional)

I used Claude as a sounding board for response structure and IAM/Terraform sanity checks, then used Codex to compare, edit, and add the supplemental Terraform examples. I validated the generated content against the assessment prompt, tightened the security findings, adjusted the service sizing/rationale to match the payment-processing context, and ran `terraform fmt` over the added Terraform snippets.
