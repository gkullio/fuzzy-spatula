---
title: "Untangling Ingress Sprawl at the BIG-IP CIS Edge"
type: ticket
points: 30
---

**Persona:** Network Engineer

:::email
from: "Platform Release Lead <release@appworld.example>"
to: "NetOps On-Call"
subject: "URGENT: 503 errors and HTTP leaks on BIG-IP VIP before RAG launch"
---
External QA tests against `https://{{ bigip_vip }}/rag/health` (host `{{ rag_host }}`) are intermittently returning `503 Service Unavailable`. Worse, plain `http://` requests are not redirecting to HTTPS, and two application namespaces appear to be fighting over the same hostname.

Please stabilize the north-south BIG-IP CIS edge before we begin migrating workloads to Gateway API.
:::

## Situation

Legacy `Ingress` resources across two namespaces (`rag-app` and `legacy-web`) define overlapping host/path rules for `{{ rag_host }}`. Meanwhile, BIG-IP Container Ingress Services (CIS) is managing a `VirtualServer` whose pool members are failing health checks or pointing to stale endpoints, and plain HTTP traffic is not properly redirected to HTTPS.

## Mission Goals

1. **Eliminate Ingress Conflicts:** Identify and remove the duplicate/conflicting legacy `Ingress` host and path overlap across namespaces so traffic ownership is deterministic.
2. **Restore CIS Pool Health:** Inspect CIS controller logs and align the `VirtualServer` configuration (`servicePort`, `healthMonitors`, and `poolMemberType`) with the active in-cluster NGINX tier so BIG-IP pool members report green with zero `503`s.
3. **Enforce Edge TLS & Redirect:** Bind a valid CIS `TLSProfile` and enable HTTP-to-HTTPS redirection on the `VirtualServer` without breaking `/rag/health`.

## Action

Audit the CIS controller logs in Kubernetes, inspect the BIG-IP virtual server/pool state and `VirtualServer` / `TLSProfile` manifests, and inspect existing `Ingress` objects across namespaces. Resolve the host/path conflict, align the CIS health monitor and service port with the active NGINX backend, and enforce TLS termination with redirect.

---

## Outcome Verification & Checks

:::test free-response
question: "Goal 1 — Which conflicting namespace and Ingress resource name was competing with the RAG application for the shared host?"
points: 10
keywords:
  - legacy-web
  - ingress
min_keywords: 1
hints:
  - text: "List Ingress objects across every namespace and inspect their spec.rules[].host entries for collisions."
    penalty: 2
  - text: "Run `kubectl get ingress -A -o wide` and inspect the duplicate host entry inside the `legacy-web` namespace."
    penalty: 3
explanation: "Removing the overlapping Ingress rule in `legacy-web` eliminates non-deterministic host/path collisions before Gateway API migration."
:::

:::test checklist
question: "Goal 2 — Which CIS VirtualServer and health-monitor mismatches caused BIG-IP pool members to fail with 503 errors? (Select all that apply)"
points: 10
options:
  - "Incorrect target servicePort / endpoint port on the VirtualServer pool"
  - "Mismatched health monitor probe path or protocol against the NGINX readiness endpoint"
  - "Incorrect poolMemberType for the cluster's CNI/NodePort networking model"
  - "Missing GatewayClass CRDs in kube-system"
correct: [0, 1, 2]
hints:
  - text: "Compare what BIG-IP CIS logs say it is pushing to AS3/BIG-IP against the actual Service ports and health endpoint exposed by NGINX."
    penalty: 2
  - text: "Check CIS controller logs (`kubectl logs` in the CIS namespace) and verify `servicePort`, `healthMonitors[].path`, and `poolMemberType` on the VirtualServer."
    penalty: 3
explanation: "BIG-IP pool members mark down (returning 503) when CIS monitors the wrong port, wrong readiness path, or incompatible poolMemberType."
:::

:::test multiple-choice
question: "Goal 3 — Once a CIS TLSProfile is referenced on the VirtualServer, which setting enforces automatic HTTP-to-HTTPS redirection at the BIG-IP edge?"
points: 10
options:
  - "tls.httpTraffic: allow"
  - "tls.httpTraffic: redirect"
  - "tls.terminate: passthrough"
  - "spec.allowHttp: true"
answer: 1
hints:
  - text: "Look at how the CIS VirtualServer CRD controls plaintext HTTP behavior when a TLSProfile is attached."
    penalty: 2
  - text: "Check the VirtualServer `spec` or `TLSProfile` documentation for `httpTraffic: redirect`."
    penalty: 3
explanation: "Setting `httpTraffic: redirect` on the CIS VirtualServer/TLSProfile instructs BIG-IP to issue a 301/302/308 redirect from HTTP to HTTPS."
:::

:::validation
title: "Check Your Work — BIG-IP CIS Edge Stability"
checks:
  - label: "20 sequential HTTPS requests to https://{{ bigip_vip }}/rag/health return HTTP 200"
    type: probe
    resource: /verify/t01/rag-health-https
    expected: "200"
  - label: "HTTP requests to http://{{ bigip_vip }}/rag/health redirect to HTTPS (301/308)"
    type: probe
    resource: /verify/t01/rag-health-redirect
    expected: "200"
  - label: "CIS VirtualServer reports Status: Ok with zero duplicate Ingress host collisions"
    type: probe
    resource: /verify/t01/cis-virtualserver-status
    expected: "200"
:::
