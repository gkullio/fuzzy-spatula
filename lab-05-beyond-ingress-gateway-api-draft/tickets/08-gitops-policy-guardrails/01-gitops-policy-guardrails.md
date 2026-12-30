---
title: "Enforcing Policy-as-Code Guardrails for Gateway API & CIS Manifests"
type: ticket
points: 30
---

**Persona:** DevSecOps Engineer

:::email
from: "GitOps CI Bot <ci@appworld.example>"
to: "DevSecOps On-Call"
subject: "BLOCKED PR #418: Gateway API policy violations detected in staging-rag"
---
Developer PR `#418` attempted to merge a staging `HTTPRoute` into the production cluster config repo with:
- `hostnames: ["*"]`
- an unapproved `gatewayClassName`
- a cross-namespace `backendRef` to `rag-shared/vector-svc` with no `ReferenceGrant`
- an unencrypted listener override

Remediate the manifests, verify negative fixtures still fail, and confirm clean cluster reconciliation.
:::

## Situation

Because Gateway API decouples infrastructure and application teams, a single permissive PR can accidentally hijack wildcard traffic or fail silently on cross-namespace resolution if GitOps policy guardrails are bypassed. Your repository includes a policy validation suite plus negative test fixtures alongside the broken PR manifests.

## Mission Goals

1. **Remediate Gateway API & CIS Violations:** Audit the broken PR manifests and fix all policy violations (explicit FQDN hostname instead of `*`, approved `GatewayClass`, and compliant TLS bindings).
2. **Authorize Cross-Namespace Access via `ReferenceGrant`:** Author a least-privilege `ReferenceGrant` inside the target `rag-shared` namespace permitting `HTTPRoute` references from the staging route's namespace strictly to `vector-svc`.
3. **Prove Policy-as-Code & Live Reconciliation:** Run the validation script confirming all negative fixtures fail while your remediated manifests pass and reconcile in-cluster (`Accepted=True`, `ResolvedRefs=True`).

## Action

Inspect the failing manifests and negative test fixtures in the lab's GitOps workspace. Fix the hostname, class, and TLS violations, add the scoped `ReferenceGrant` in the target namespace, execute the policy validation script, and apply the remediated manifests to confirm clean Gateway API status conditions.

---

## Outcome Verification & Checks

:::test checklist
question: "Goal 1 — Which security and governance defects in PR #418 had to be remediated before the manifests could pass policy-as-code validation? (Select all that apply)"
points: 10
options:
  - "Wildcard hostname (`*`) that risked matching/hijacking unintended production domains"
  - "Unapproved `GatewayClass` reference"
  - "Unencrypted / non-compliant listener TLS override"
  - "Using YAML instead of JSON"
correct: [0, 1, 2]
hints:
  - text: "Review the CI failure report and run the policy validation script to see each rule violated by PR #418."
    penalty: 2
  - text: "Replace `hostnames: [\"*\"]` with an explicit FQDN, use the approved `nginx` GatewayClass, and restore compliant TLS settings."
    penalty: 3
explanation: "Policy-as-code guardrails block wildcard hostnames, unapproved GatewayClasses, and insecure listener overrides before they reach the cluster."
:::

:::test multiple-choice
question: "Goal 2 — In which Kubernetes namespace must the `ReferenceGrant` be created to permit an `HTTPRoute` in namespace `staging-rag` to route to `Service/vector-svc` in namespace `rag-shared`?"
points: 10
options:
  - "In `staging-rag` (the HTTPRoute's namespace)"
  - "In `rag-shared` (the target Service's namespace)"
  - "In `kube-system`"
  - "No ReferenceGrant is needed for cross-namespace Service references"
answer: 1
hints:
  - text: "Think about Kubernetes ownership: who should have authority to grant permission to access a Service in `rag-shared`?"
    penalty: 2
  - text: "A `ReferenceGrant` always lives in the *target* (`to`) namespace (`rag-shared`), explicitly naming `from` (`staging-rag`, `HTTPRoute`) and `to` (`Service/vector-svc`)."
    penalty: 3
explanation: "Placing the `ReferenceGrant` in the target namespace (`rag-shared`) ensures target owners explicitly approve cross-namespace references."
:::

:::test free-response
question: "Goal 3 — Which `HTTPRoute` status condition transitions from `False` (`RefNotPermitted`) to `True` once the `ReferenceGrant` is applied in `rag-shared`?"
points: 10
keywords:
  - ResolvedRefs
min_keywords: 1
hints:
  - text: "Inspect `kubectl describe httproute` before and after creating the `ReferenceGrant` and look at the condition alongside `Accepted`."
    penalty: 2
  - text: "Look for the `ResolvedRefs` condition under `status.parents[].conditions[]`."
    penalty: 3
explanation: "`ResolvedRefs` validates that all `backendRefs` exist and are permitted across namespaces via `ReferenceGrant`."
:::

:::validation
title: "Check Your Work — GitOps Policy Guardrails"
checks:
  - label: "All negative test fixtures fail the repository policy-as-code validation suite"
    type: probe
    resource: /verify/t08/policy-negative-fixtures
    expected: "200"
  - label: "Remediated PR #418 manifests pass 100% of policy checks"
    type: probe
    resource: /verify/t08/policy-remediated-pass
    expected: "200"
  - label: "Applied HTTPRoute reports Accepted=True and ResolvedRefs=True and returns HTTP 200"
    type: probe
    resource: /verify/t08/gitops-httproute-reconciled
    expected: "200"
:::
