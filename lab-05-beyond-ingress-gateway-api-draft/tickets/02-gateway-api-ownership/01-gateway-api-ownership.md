---
title: "Separating Platform Ownership from App Routing with Gateway API & NGF"
type: ticket
points: 30
---

**Persona:** DevOps Engineer

:::alert
severity: warning
source: Platform Architecture Review
---
A shared legacy `Ingress` snippet recently overwrote timeout settings for neighboring production services, and an unapproved namespace attempted to claim `{{ rag_host }}`. All new traffic must move to **NGINX Gateway Fabric (NGF)** using Kubernetes **Gateway API** role separation.
:::

## Situation

Your cluster has NGINX Gateway Fabric installed, along with a legacy `rag-web` `Ingress` and a rogue test namespace (`untrusted-dev`) attempting to attach routes to shared edge listeners. Platform engineering wants infrastructure operators to own the `Gateway` listener and TLS boundary, while application teams independently own `HTTPRoute` resources only inside approved namespaces.

## Mission Goals

1. **Enforce Gateway Attachment Boundaries:** Deploy an NGF-backed `Gateway` (`gatewayClassName: nginx`) with a TLS listener configured to allow `HTTPRoute` attachment **only** from namespaces carrying the approved team label.
2. **Migrate `rag-web` to `HTTPRoute`:** Create a dedicated `HTTPRoute` for `rag-web` preserving its `PathPrefix` routing and retire the legacy `rag-web` `Ingress` cleanly.
3. **Prove Multi-Tenant Governance:** Verify that the authorized `rag-web` `HTTPRoute` reconciles (`Accepted=True`, `ResolvedRefs=True`) while a route in `untrusted-dev` targeting the same `Gateway` is rejected.

## Action

Inspect the NGF `GatewayClass` and namespace labels across the cluster. Author and apply the platform `Gateway` with `allowedRoutes` selector constraints, migrate `rag-web` onto an `HTTPRoute`, remove the legacy `Ingress`, and test route attachment behavior from both `{{ rag_namespace }}` and `untrusted-dev`.

---

## Outcome Verification & Checks

:::test multiple-choice
question: "Goal 1 — Which Gateway listener configuration restricts HTTPRoute attachment exclusively to namespaces bearing a specific platform-approved label?"
points: 10
options:
  - "spec.listeners[].allowedRoutes.namespaces.from: All"
  - "spec.listeners[].allowedRoutes.namespaces.from: Same"
  - "spec.listeners[].allowedRoutes.namespaces.from: Selector with matchLabels"
  - "spec.addresses[].type: NamedAddress"
answer: 2
hints:
  - text: "Think about how Gateway API allows a centralized Gateway in an infrastructure namespace to accept routes from multiple approved app namespaces—but not arbitrary ones."
    penalty: 2
  - text: "Inspect `spec.listeners[].allowedRoutes.namespaces` in the Gateway API spec; `from: Selector` pairs with `selector.matchLabels`."
    penalty: 3
explanation: "Using `from: Selector` with `matchLabels` allows the platform team to centrally control which labeled application namespaces can attach routes to the shared Gateway."
:::

:::test ordering
question: "Goal 2 — Place the migration steps in the proper order to transition `rag-web` from legacy Ingress to NGF Gateway API without dropping traffic."
points: 10
options:
  - "Delete the legacy `rag-web` Ingress resource"
  - "Deploy the NGF `Gateway` with TLS listener and `allowedRoutes` selector"
  - "Verify `HTTPRoute` reports `Accepted=True` and `ResolvedRefs=True` and serves HTTP 200"
  - "Create the `rag-web` `HTTPRoute` referencing the `Gateway` via `parentRefs`"
order: [1, 3, 2, 0]
hints:
  - text: "Never delete the legacy route before the new Gateway API control plane has accepted and programmed the replacement route."
    penalty: 2
  - text: "First stand up the `Gateway`, next attach the `HTTPRoute`, verify its status and HTTP 200 response, and finally retire the legacy `Ingress`."
    penalty: 3
explanation: "Establishing and verifying the Gateway and HTTPRoute before deleting the legacy Ingress prevents a cutover outage."
:::

:::test free-response
question: "Goal 3 — What `Reason` string appears in the `Accepted=False` status condition of the unauthorized `untrusted-dev` HTTPRoute when the Gateway rejects it?"
points: 10
keywords:
  - NotAllowedByListeners
min_keywords: 1
hints:
  - text: "Apply or inspect the test HTTPRoute in `untrusted-dev` with `kubectl describe httproute` and examine `Status.Parents[].Conditions`."
    penalty: 2
  - text: "Look at the `Reason` field under the `Accepted` condition (`Accepted: False`) returned by NGF."
    penalty: 3
explanation: "Gateway API controllers set `Accepted: False` with reason `NotAllowedByListeners` when a route violates the Gateway listener's `allowedRoutes` policy."
:::

:::validation
title: "Check Your Work — Gateway API Role Separation"
checks:
  - label: "NGF Gateway reports Programmed=True and Accepted=True"
    type: probe
    resource: /verify/t02/ngf-gateway-programmed
    expected: "200"
  - label: "rag-web HTTPRoute serves HTTP 200 and legacy rag-web Ingress is retired"
    type: probe
    resource: /verify/t02/rag-web-httproute
    expected: "200"
  - label: "Unauthorized HTTPRoute in untrusted-dev is rejected with NotAllowedByListeners"
    type: probe
    resource: /verify/t02/untrusted-route-rejected
    expected: "200"
:::
