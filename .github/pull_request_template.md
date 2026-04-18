## Summary

What changed and why?

## Type of Change

- [ ] Infrastructure
- [ ] Kubernetes workload
- [ ] IAM / identity
- [ ] Secrets / configuration
- [ ] Observability / alerting
- [ ] Documentation

## Risk / Impact

- [ ] Production-impacting
- [ ] Customer-facing
- [ ] Payment or financial-data path
- [ ] Security-sensitive
- [ ] Low-risk / non-production only

Describe the blast radius and rollback plan:

## Security Checklist

- [ ] No hardcoded credentials, tokens, or connection strings
- [ ] Secrets come from approved sources such as AWS Secrets Manager, SSM Parameter Store, ESO, Secrets Store CSI, or Vault
- [ ] IAM permissions are least-privilege and scoped to service-owned resources
- [ ] IRSA trust policy or Pod Identity association is scoped to the intended namespace/service account
- [ ] No wildcard `Action = "*"` or `Resource = "*"` without a documented exception
- [ ] KMS decrypt access is scoped to required keys
- [ ] BetterLeaks / secret scanning passed or findings are documented

## Kubernetes / Platform Checklist

- [ ] Namespace and service account are correct
- [ ] Resource requests and limits are set
- [ ] Readiness/liveness/startup probes are set where applicable
- [ ] PodDisruptionBudget / topology spread / anti-affinity considered for production
- [ ] Istio policies are updated if service-to-service access changed
- [ ] KEDA/HPA behavior considered for worker or traffic-scaling changes

## Data / Reliability Checklist

- [ ] Production databases use encryption, backups, and final snapshots
- [ ] Multi-AZ or equivalent HA is enabled where required
- [ ] Migration/rollback plan is documented for schema or data changes
- [ ] Idempotency/retry behavior is safe for payment or disbursement flows
- [ ] Alerts and dashboards are updated for new failure modes

## Cost / Capacity

- [ ] Sizing is based on expected load or observed metrics
- [ ] Scaling limits protect downstream systems and cost boundaries
- [ ] Cost impact is understood for production changes

## Validation

Commands run, plans reviewed, dashboards checked, or tests performed:

```text

```

## Notes for Reviewers

Anything specific reviewers should focus on?

