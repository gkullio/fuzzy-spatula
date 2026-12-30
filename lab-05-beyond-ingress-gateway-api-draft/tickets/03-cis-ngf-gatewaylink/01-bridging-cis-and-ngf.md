---
title: "Bridging BIG-IP CIS and NGINX Gateway Fabric with GatewayLink"
type: ticket
points: 30
---

**Persona:** Network Engineer

:::diagram
title: "Target Edge-to-Cluster Topology (GatewayLink)"
direction: LR
---
nodes:
  - id: client
    label: "External Client"
    icon: user
  - id: bigip
    label: "BIG-IP (via CIS)"
    icon: shield
  - id: ngf
    label: "NGF Data Plane"
    icon: server
  - id: rag
    label: "RAG Pods"
    icon: app
edges:
  - from: client
    label: "HTTPS"
  - from: bigip
    label: "GatewayLink"
  - from: ngf
    label: "HTTPRoute"
:::

## Situation

Your NGF `Gateway` is serving traffic inside the cluster, but external users hitting `https://{{ bigip_vip }}` still hit the legacy tier. Pointing BIG-IP CIS directly at ephemeral application pods would cause heavy BIG-IP control-plane churn during autoscale events, yet placing NGF behind BIG-IP currently hides real client IP addresses and triggers readiness mismatches.

## Mission Goals

1. **Provision GatewayLink Integration:** Configure NGF's `ExternalLoadBalancer` custom resource so BIG-IP CIS dynamically targets the stable NGF data-plane pods rather than individual application pods.
2. **Align `NginxProxy` Probing & Client IP:** Configure `NginxProxy` settings so NGF exposes the `/nginx-ready` health probe for BIG-IP and preserves real client IPs (`rewriteClientIP` / `PROXY` protocol or trusted `X-Forwarded-For`).
3. **Verify End-to-End Context Propagation:** Confirm that requests arriving via BIG-IP preserve both the original `Host` header and real client IP all the way to `/rag/whoami`.

## Action

Inspect the NGF `NginxProxy` configuration, NGF data-plane Service, and BIG-IP CIS CRDs. Create/reconcile the `ExternalLoadBalancer` resource targeting your NGF `Gateway`, align client-IP rewriting and `/nginx-ready` health probing, and validate echoed headers at `/rag/whoami` through the BIG-IP VIP.

---

## Outcome Verification & Checks

:::test multiple-choice
question: "Goal 1 — Why does GatewayLink (`ExternalLoadBalancer`) point BIG-IP CIS at NGF data-plane endpoints instead of directly at application pod IPs?"
points: 10
options:
  - "Because BIG-IP cannot perform TCP or HTTP health checks"
  - "To decouple perimeter BIG-IP pool updates from ephemeral app-pod churn while letting NGF manage dynamic L7 routing inside the cluster"
  - "Because Gateway API prohibits TLS termination on BIG-IP"
  - "To bypass Kubernetes Services completely"
answer: 1
hints:
  - text: "Consider what happens to BIG-IP AS3 declarations when 200 microservice pods scale up and down every minute."
    penalty: 2
  - text: "GatewayLink gives BIG-IP a stable data-plane target (the NGF proxy tier), isolating app-pod volatility behind NGF."
    penalty: 3
explanation: "GatewayLink stabilizes the BIG-IP control plane by tracking the NGF data plane while NGF dynamically routes to shifting application pods."
:::

:::test checklist
question: "Goal 2 — Which two NGF `NginxProxy` / GatewayLink alignments ensure BIG-IP CIS sees healthy NGF pods and NGF preserves the real client IP? (Select 2)"
points: 10
options:
  - "Align BIG-IP health monitoring with NGF's `/nginx-ready` readiness endpoint"
  - "Configure `rewriteClientIP` (PROXY protocol or trusted `X-Forwarded-For` header addresses) on `NginxProxy`"
  - "Disable all health monitors on the BIG-IP pool"
  - "Force every application pod to use hostNetwork: true"
correct: [0, 1]
hints:
  - text: "Think about what BIG-IP needs in order to verify NGF proxy readiness, and what NGINX needs in order to trust an upstream proxy's client IP."
    penalty: 2
  - text: "Check `NginxProxy` `spec.telemetry` / `spec.rewriteClientIP` and the NGF readiness probe path `/nginx-ready`."
    penalty: 3
explanation: "BIG-IP monitors `/nginx-ready` to drain/route accurately, and `NginxProxy` `rewriteClientIP` ensures NGF extracts the real client IP instead of BIG-IP's SNAT IP."
:::

:::test free-response
question: "Goal 3 — After sending a request through `https://{{ bigip_vip }}/rag/whoami`, which two HTTP metadata elements must match the caller's original request rather than BIG-IP's internal SNAT or Service IP?"
points: 10
keywords:
  - Host
  - client
  - X-Forwarded-For
min_keywords: 1
hints:
  - text: "Inspect the JSON/text output from `/rag/whoami` and verify what NGF needs for `HTTPRoute` matching and what downstream audit logs need for source identity."
    penalty: 2
  - text: "Confirm both the `Host` header and the preserved `client` IP (`X-Forwarded-For` / `X-Real-IP`) match the originating client."
    penalty: 3
explanation: "Preserving both `Host` and client IP (`X-Forwarded-For` / `X-Real-IP`) enables accurate NGF `HTTPRoute` matching and downstream logging/rate-limiting."
:::

:::validation
title: "Check Your Work — GatewayLink Bridge"
checks:
  - label: "ExternalLoadBalancer resource status is Ready and BIG-IP pool targets NGF data-plane pods"
    type: probe
    resource: /verify/t03/ngf-externalloadbalancer-ready
    expected: "200"
  - label: "BIG-IP pool health monitor passes against NGF /nginx-ready"
    type: probe
    resource: /verify/t03/bigip-nginx-ready-monitor
    expected: "200"
  - label: "GET https://{{ bigip_vip }}/rag/whoami echoes preserved Host and client IP"
    type: probe
    resource: /verify/t03/rag-whoami-echo
    expected: "200"
:::
