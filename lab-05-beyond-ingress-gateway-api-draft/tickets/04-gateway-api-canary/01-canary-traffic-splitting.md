---
title: "Executing a Zero-Downtime Canary Cutover with Gateway API Traffic Splitting"
type: ticket
points: 30
---

**Persona:** DevOps Engineer

:::chat
channel: "#rag-release"
---
- from: "ML Platform Lead"
  time: "10:12"
  text: "`rag-api-v2` is healthy in `{{ rag_namespace }}`. We need 10% of `/api/v1/query` traffic shifted to `v2`, plus a deterministic header override (`X-Canary: true`) for QA."
- from: "NetOps Lead"
  time: "10:14"
  text: "Remember: no change tickets on BIG-IP CIS for app releases. Handle the split purely in Gateway API on NGF."
:::

## Situation

Under legacy `Ingress`, canary routing required vendor-specific annotations and risked reloading controllers mid-flight. With GatewayLink bridging BIG-IP CIS to NGF, you can implement portable traffic splitting directly in `HTTPRoute` while tagging responses so observability tools confirm which rule matched.

:::tip
**AI Rollout Tie-In:** The exact same `backendRefs[].weight` pattern carries directly over to AI model rollouts when splitting traffic between two GAIE `InferencePool` backends (`v1` and `v2`)—NGF chooses the target `InferencePool` by weight first, and each pool's Endpoint Picker selects the optimal pod inside it without touching BIG-IP CIS.
:::

## Mission Goals

1. **Deterministic QA Header Routing:** Configure `HTTPRoute` rule ordering so requests with `X-Canary: true` on `/api/v1/query` route 100% deterministically to `rag-api-v2`.
2. **Portable Weighted Canary Split:** Implement a 90/10 weighted `backendRefs` split (`rag-api-v1` / `rag-api-v2`) for standard `/api/v1/query` requests inside NGF without modifying BIG-IP CIS or the `Gateway`.
3. **Response Header Telemetry:** Add a Gateway API `ResponseHeaderModifier` filter on the canary rule (e.g., `X-Route-Policy: canary`) and verify zero dropped requests across both QA and production traffic.

## Action

Inspect the existing `rag-api` `HTTPRoute` and backend Services (`rag-api-v1` and `rag-api-v2`). Restructure the `HTTPRoute` rules to handle header-based precedence, weighted backends, and response header tagging, then test via `https://{{ bigip_vip }}/api/v1/query`.

---

## Outcome Verification & Checks

:::test multiple-choice
question: "Goal 1 — Why must the `X-Canary: true` rule remain distinct from (and higher priority than) the general `/api/v1/query` rule in `HTTPRoute`?"
points: 10
options:
  - "Because Gateway API evaluates most-specific matches (path + header) ahead of path-only matches so QA traffic bypasses the 90/10 split"
  - "Because NGF only supports one `backendRef` per `HTTPRoute` file"
  - "Because BIG-IP CIS strips all HTTP headers unless two rules exist"
  - "Because `X-Canary` triggers a Gateway restart"
answer: 0
hints:
  - text: "Think about Gateway API rule precedence when two rules match the same path prefix, and one also adds a header match."
    penalty: 2
  - text: "Rule 1 matches both `/api/v1/query` and `X-Canary: true` (targeting `rag-api-v2` only), whereas Rule 2 matches `/api/v1/query` alone with 90/10 weights."
    penalty: 3
explanation: "Gateway API prioritizes the more specific match (path + header), ensuring QA traffic deterministically hits `rag-api-v2` while other users hit the 90/10 split."
:::

:::test free-response
question: "Goal 2 — In a Gateway API `HTTPRoute`, which field inside each entry of `backendRefs` controls the 90/10 traffic distribution between `rag-api-v1` and `rag-api-v2`?"
points: 10
keywords:
  - weight
min_keywords: 1
hints:
  - text: "Look at the schema of `spec.rules[].backendRefs[]` in Kubernetes Gateway API."
    penalty: 2
  - text: "Each service reference accepts a numeric `weight` field (e.g., `weight: 90` and `weight: 10`)."
    penalty: 3
explanation: "Setting `weight: 90` on `rag-api-v1` and `weight: 10` on `rag-api-v2` natively splits traffic at NGF without touching BIG-IP CIS."
:::

:::test multiple-choice
question: "Goal 3 — Which built-in Gateway API `HTTPRoute` filter adds `X-Route-Policy: canary` to responses returned from the canary backend?"
points: 10
options:
  - "RequestHeaderModifier"
  - "ResponseHeaderModifier"
  - "RequestMirror"
  - "URLRewrite"
answer: 1
hints:
  - text: "Distinguish filters that alter inbound requests sent to the backend from filters that alter outbound responses returned to the client."
    penalty: 2
  - text: "Use `type: ResponseHeaderModifier` under `spec.rules[].filters[]` with `add` or `set`."
    penalty: 3
explanation: "`ResponseHeaderModifier` injects or updates headers on HTTP responses sent back to the client, aiding canary verification."
:::

:::validation
title: "Check Your Work — Portable Canary Cutover"
checks:
  - label: "20 requests with X-Canary: true return rag-api-v2 (100%) and X-Route-Policy header"
    type: probe
    resource: /verify/t04/canary-header-100pct
    expected: "200"
  - label: "100 standard requests distribute ~90% to v1 and ~10% to v2 with zero errors"
    type: probe
    resource: /verify/t04/canary-weighted-90-10
    expected: "200"
  - label: "BIG-IP CIS VirtualServer / ExternalLoadBalancer remained unchanged"
    type: probe
    resource: /verify/t04/cis-unchanged
    expected: "200"
:::
