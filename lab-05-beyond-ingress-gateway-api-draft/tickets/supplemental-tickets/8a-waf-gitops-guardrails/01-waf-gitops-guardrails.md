---
title: "Enforcing GitOps Policy-as-Code Guardrails for WAFPolicy & Gateway API"
type: ticket
points: 30
---

**Persona:** DevSecOps Engineer

:::email
from: "GitOps CI Bot <ci@appworld.example>"
to: "DevSecOps On-Call"
subject: "BLOCKED PR #419: WAFPolicy & Gateway API security guardrails failed in staging-rag"
---
Developer PR `#419` attempted to merge a staging `HTTPRoute` + `WAFPolicy` override into the cluster config repository with four violations:
- `hostnames: ["*"]` and an unapproved `gatewayClassName`
- A `WAFPolicy` referencing an unapproved/transparent debug bundle that would downgrade Gateway-inherited blocking protection
- An unencrypted listener override
- A cross-namespace `backendRef` to `rag-shared/vector-svc` missing a `ReferenceGrant`

Remediate the manifests, verify negative fixtures fail policy checks, and confirm clean cluster reconciliation.
:::

## Situation

Because NGF supports **inherited policy attachment** for `WAFPolicy`, a developer who attaches a permissive route-level `WAFPolicy` (such as a `transparent` or unapproved policy bundle) can unintentionally weaken security inherited from the platform `Gateway`—just as wildcard hostnames or unverified cross-namespace references can break tenant isolation. Your GitOps repo includes policy-as-code rules and negative fixtures covering both Gateway API boundaries and `WAFPolicy` compliance.

## Mission Goals

1. **Remediate Gateway API & `WAFPolicy` Violations:** Fix PR `#419` by removing wildcard hostnames (`*`), restoring the approved `GatewayClass` and TLS configuration, and replacing the insecure `WAFPolicy` bundle/source with the approved blocking policy bundle.
2. **Enforce Cross-Namespace `ReferenceGrant` Least Privilege:** Author a scoped `ReferenceGrant` in `rag-shared` permitting `staging-rag` `HTTPRoute` references strictly to `Service/vector-svc`.
3. **Prove Policy-as-Code & Live Reconciliation:** Run the validation suite confirming all negative fixtures (including insecure `WAFPolicy` overrides) fail CI while remediated manifests pass and reconcile (`Accepted=True`, `ResolvedRefs=True`).

## Action

Inspect PR `#419` and the negative fixtures in the GitOps workspace. Remediate the hostname, `GatewayClass`, TLS, and `WAFPolicy` policy-source violations, create the scoped `ReferenceGrant` in `rag-shared`, execute the policy validation suite, and apply the manifests to confirm both `HTTPRoute` and `WAFPolicy` reconcile cleanly.

---

## Outcome Verification & Checks

:::test checklist
question: "Goal 1 — Which security and governance defects in PR #419 had to be remediated before the manifests could pass policy-as-code validation? (Select all that apply)"
points: 10
options:
  - "Wildcard hostname (`*`) and unapproved `GatewayClass` reference"
  - "Route-level `WAFPolicy` referencing an unapproved/transparent bundle that downgraded inherited blocking protection"
  - "Unencrypted / non-compliant listener TLS override"
  - "Using `ReferenceGrant` inside the target namespace `rag-shared`"
correct: [0, 1, 2]
hints:
  - text: "Review the CI failure report for both Gateway API routing defects and `WAFPolicy` inheritance/bundle violations."
    penalty: 2
  - text: "Fix `hostnames: [\"*\"]`, the `GatewayClass`, the TLS listener override, and point `WAFPolicy` to the approved blocking bundle URL/source."
    penalty: 3
explanation: "Policy-as-code guardrails block wildcard hostnames, unapproved `GatewayClass` names, insecure TLS overrides, and unauthorized `WAFPolicy` downgrades before deployment."
:::

:::test multiple-choice
question: "Goal 2 — Why must policy-as-code guardrails inspect route-level `WAFPolicy` attachments even when the platform `Gateway` already has a blocking `WAFPolicy` attached?"
points: 10
options:
  - "Because `WAFPolicy` follows Gateway API inherited attachment, meaning an app-team route-level `WAFPolicy` can override or weaken the `Gateway` baseline for that route"
  - "Because `Gateway`-level `WAFPolicy` only inspects HTTP/1.0 traffic"
  - "Because `ReferenceGrant` automatically disables `WAFPolicy` on all routes"
  - "Because `WAFPolicy` cannot target `HTTPRoute` objects"
answer: 0
hints:
  - text: "Think about how Gateway API inherited policy attachment resolves conflicts between a parent `Gateway` policy and a child `HTTPRoute` policy."
    penalty: 2
  - text: "In NGF, a `WAFPolicy` attached to an `HTTPRoute` overrides the `Gateway`-level `WAFPolicy` for that route unless restricted by policy-as-code or RBAC."
    penalty: 3
explanation: "Inherited attachment lets route-level policies override Gateway defaults, so GitOps guardrails must forbid unauthorized `WAFPolicy` downgrades or unapproved bundle sources."
:::

:::test free-response
question: "Goal 3 — After placing the `ReferenceGrant` in `rag-shared` and fixing the `WAFPolicy` bundle reference, which two status conditions report `True` across the applied `HTTPRoute` and `WAFPolicy` resources?"
points: 10
keywords:
  - Accepted
  - ResolvedRefs
min_keywords: 2
hints:
  - text: "Inspect `kubectl describe httproute` and `kubectl describe wafpolicy` after applying the remediated PR."
    penalty: 2
  - text: "`WAFPolicy` and `HTTPRoute` confirm acceptance via `Accepted=True`, and cross-namespace `backendRefs` confirm resolution via `ResolvedRefs=True`."
    penalty: 3
explanation: "Valid `WAFPolicy` and `HTTPRoute` objects report `Accepted=True`, and a valid `ReferenceGrant` transitions `HTTPRoute` `ResolvedRefs` to `True`."
:::

:::validation
title: "Check Your Work — WAF & Gateway API GitOps Guardrails"
checks:
  - label: "All negative test fixtures (including WAF downgrade fixtures) fail policy-as-code validation"
    resource: waf-policy-negative-fixtures
    expected: "fail-as-expected"
  - label: "Remediated PR #419 manifests pass 100% of policy checks"
    resource: waf-policy-remediated-pass
    expected: "pass"
  - label: "Applied HTTPRoute and WAFPolicy report Accepted=True and ResolvedRefs=True with HTTP 200"
    resource: waf-gitops-reconciled
    expected: "True"
:::
