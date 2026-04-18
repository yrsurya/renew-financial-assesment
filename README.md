# Renew Financial Platform Engineering Assessment

This repository contains my completed Sr. Platform Engineer technical assessment.

## Start Here

- Main written submission: [`assessment/RESPONSES.md`](assessment/RESPONSES.md)
- Supplemental implementation examples: [`assessment/supplemental/`](assessment/supplemental/)
- Architecture decisions: [`docs/DECISIONS.md`](docs/DECISIONS.md)
- Payment processor runbook: [`docs/RUNBOOK.md`](docs/RUNBOOK.md)
- Original prompt PDF: [`assessment/Sr_Platform_Engineer_Technical Assessment.pdf`](assessment/Sr_Platform_Engineer_Technical%20Assessment.pdf)

## Repository Layout

```text
assessment/
  RESPONSES.md
  Sr_Platform_Engineer_Technical Assessment.pdf
  supplemental/
    README.md
    section1-fixed-pr/
      fixed_pull_request.tf
    section1-platform-options/
      pod_identity_association.tf
      identity_module_shape.tf
      ack-pod-identity-role.yaml
      secret-provider-class.yaml
      external-secret.yaml
      kyverno-iam-guardrails.yaml
      opa-terraform-iam.rego
      checkov.yaml
      shift-left-scanning.yml
    section2-irsa-module/
      main.tf
      variables.tf
      outputs.tf
    section2-irsa-usage/
      example.tf
    section3-payment-processor/
      dev.tf
      prod.tf
      keda-scaledobject.yaml
      istio-policies.yaml
docs/
  DECISIONS.md
  RUNBOOK.md
```

## Notes

The supplemental code is intentionally written as implementation examples rather than a fully deployable Terraform Cloud workspace. In a production repository, provider configuration, backend configuration, module version pins, workspace wiring, and environment-specific values would be managed through the platform's standard Terraform layout.

I included these examples to show how I would turn the assessment recommendations into practical infrastructure patterns: least-privilege service identities, secret delivery, policy-as-code guardrails, shift-left scanning, payment-service sizing, event-driven autoscaling, and Istio mesh controls.

## CI Examples

- `.github/workflows/secrets-scan.yml` runs BetterLeaks against git history and uploads SARIF.
- `.betterleaks.toml` extends the default BetterLeaks rules and narrowly allowlists intentional fake secrets from the assessment prompt/examples.
- `.github/pull_request_template.md` prompts authors to document security, IAM, secrets, reliability, observability, cost, and rollout considerations.
