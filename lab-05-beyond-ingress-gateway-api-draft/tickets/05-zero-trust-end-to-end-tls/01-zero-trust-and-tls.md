---
title: "Enforcing Zero-Trust Ingress Boundaries & End-to-End TLS Across CIS and NGF"
type: ticket
points: 30
---

**Persona:** SecOps Engineer

:::alert
severity: critical
source: Pre-Launch Security Audit
---
Three high-severity findings block production go-live:
1. `/admin/reindex` on the RAG vector store is reachable externally via `https://{{ bigip_vip }}`.
2. Traffic from BIG-IP to NGF crosses the cluster network in plaintext HTTP.
3. NGF does not validate the TLS certificate of the sensitive RAG backend service.
:::

## Situation

Even with perimeter TLS on BIG-IP, leaving internal administrative paths attached to public `HTTPRoute` definitions and running plaintext or unverified hops inside the cluster violates zero-trust standards. You must secure the path from external edge through NGF all the way to the RAG backend pods.

:::note
**AI Inference Tie-In:** The same `BackendTLSPolicy` mechanism applies when NGF's `endpoint-picker-shim` connects over TLS to a Gateway API Inference Extension Endpoint Picker (`EPP`) Service—attaching a `BackendTLSPolicy` to the EPP Service eliminates unverified TLS warnings in zero-trust AI clusters.
:::

## Mission Goals

1. **Isolate Administrative Routes:** Remove `/admin/reindex` from the external `Gateway` / `HTTPRoute` surface so external callers receive `403` or `404`, while internal cluster callers can still access `/admin/reindex`.
2. **Enforce BIG-IP ↔ NGF TLS Re-Encryption:** Enable an HTTPS listener on the NGF `Gateway` and configure CIS `TLSProfile` (`reencrypt` / server-side TLS) so traffic between BIG-IP and NGF is encrypted.
3. **Validate Backend TLS via `BackendTLSPolicy`:** Bind a Gateway API `BackendTLSPolicy` to the sensitive RAG backend `Service` referencing the trusted CA `ConfigMap` so NGF verifies the upstream certificate.

## Action

Audit the public `HTTPRoute`, the NGF `Gateway` listeners, the CIS `TLSProfile`/VirtualServer settings, and the backend TLS CA `ConfigMap`. Isolate `/admin/reindex`, configure TLS re-encryption from BIG-IP to NGF, and apply `BackendTLSPolicy` for NGF-to-backend trust.

---

## Outcome Verification & Checks

:::test multiple-choice
question: "Goal 1 — What is the cleanest Gateway API pattern to keep `/admin/reindex` reachable internally while ensuring it is never exposed on the public BIG-IP VIP?"
points: 10
options:
  - "Expose `/admin/reindex` on the public HTTPRoute and rely on browser obscurity"
  - "Remove `/admin/reindex` from the external HTTPRoute and bind administrative routes only to a separate internal-only Gateway/listener"
  - "Add `allowAll: true` to the Gateway `allowedRoutes` section"
  - "Disable TLS on the BIG-IP VirtualServer"
answer: 1
hints:
  - text: "Think about blast-radius isolation between public edge listeners and internal-only cluster listeners."
    penalty: 2
  - text: "Keep `/admin/reindex` off any `HTTPRoute` attached to the GatewayLink-exposed external `Gateway`, serving it only internally."
    penalty: 3
explanation: "Separating external and internal Gateways guarantees administrative routes cannot be reached from the public BIG-IP VIP."
:::

:::test checklist
question: "Goal 2 — Which two configurations must align to achieve TLS re-encryption between BIG-IP (CIS) and NGF? (Select 2)"
points: 10
options:
  - "An HTTPS listener with a valid TLS certificate Secret on the NGF Gateway"
  - "A CIS TLSProfile / server-side TLS configuration instructing BIG-IP to connect to NGF's HTTPS port over TLS"
  - "Disabling `ClientSettingsPolicy` across all namespaces"
  - "Setting `httpTraffic: allow` in plaintext on port 80 only"
correct: [0, 1]
hints:
  - text: "Re-encryption requires TLS termination on BIG-IP AND a fresh TLS session initiated by BIG-IP to NGF."
    penalty: 2
  - text: "Verify NGF's `Gateway` has an HTTPS listener with `certificateRefs`, and CIS configures BIG-IP server-side SSL toward NGF's TLS port."
    penalty: 3
explanation: "BIG-IP re-encryption terminates client TLS at the edge and initiates an encrypted TLS connection to NGF's HTTPS listener."
:::

:::test free-response
question: "Goal 3 — Which Kubernetes Gateway API resource kind did you apply so NGF verifies the RAG backend Service's TLS certificate against the cluster CA?"
points: 10
keywords:
  - BackendTLSPolicy
min_keywords: 1
hints:
  - text: "Look for the standard Gateway API policy resource that attaches to a backend `Service` (`targetRefs`) and references a CA `ConfigMap` (`caCertificateRefs`)."
    penalty: 2
  - text: "Check `kubectl get backendtlspolicy -A` and inspect its `Accepted=True` condition."
    penalty: 3
explanation: "`BackendTLSPolicy` defines upstream TLS validation (hostname + CA certificates) from the Gateway (NGF) to backend Kubernetes Services."
:::

:::validation
title: "Check Your Work — Zero-Trust & End-to-End TLS"
checks:
  - label: "External curl to https://{{ bigip_vip }}/admin/reindex returns 403 or 404 (internal access remains 200)"
    type: probe
    resource: /verify/t05/admin-reindex-isolated
    expected: "200"
  - label: "CIS TLSProfile / BIG-IP pool connects to NGF over encrypted HTTPS listener"
    type: probe
    resource: /verify/t05/cis-ngf-reencrypt
    expected: "200"
  - label: "BackendTLSPolicy reports Accepted=True and external /rag/ returns HTTP 200"
    type: probe
    resource: /verify/t05/backend-tls-accepted
    expected: "200"
:::
