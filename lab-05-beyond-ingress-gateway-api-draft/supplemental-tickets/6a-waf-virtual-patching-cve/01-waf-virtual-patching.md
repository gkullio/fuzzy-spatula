---
title: "Virtual Patching & Multi-Container Upgrades with F5 WAF for NGINX"
type: ticket
points: 30
---

**Persona:** DevSecOps Engineer

:::alert
severity: critical
source: Security Response (Post-Mythos Advisory)
---
A critical L7 request-parsing and HTTP/2 CVE is actively being scanned against `https://{{ bigip_vip }}`. Management demands **immediate virtual patching** using **F5 WAF for NGINX** (`WAFPolicy`) before rolling out the patched NGINX Plus and WAF container images across `{{ ngf_namespace }}`—with **zero dropped requests**.
:::

## Situation

Because NGF runs F5 WAF for NGINX using an NGINX Plus data plane paired with `waf-enforcer` and `waf-config-mgr` sidecar containers (enabled via `NginxProxy`), patching is a two-stage operation. First, you must deploy a compiled `.tgz` WAF virtual-patch bundle via `WAFPolicy` so attacks are blocked immediately without waiting for image rollouts. Second, you must harden multi-replica HA, `PodDisruptionBudget`, and graceful pod draining (accounting for sidecar shutdown and bundle load times) so BIG-IP CIS removes terminating pods via `/nginx-ready` before connections close.

## Mission Goals

1. **Audit Multi-Container NGF & WAF Images:** Inspect all containers in `{{ ngf_namespace }}` (NGF control plane, NGINX Plus data plane, `waf-enforcer`, and `waf-config-mgr`) to identify every pre-patch image version.
2. **Apply an Emergency `WAFPolicy` Virtual Patch:** Attach a `WAFPolicy` referencing the compiled `.tgz` mitigation bundle so exploit probes are blocked (`403` / WAF support ID) immediately at NGF while `Accepted=True` is verified.
3. **Execute Zero-Downtime Multi-Container Rolling Patch:** Harden HA (`replicas >= 2`), `PodDisruptionBudget`, and graceful drain timing relative to BIG-IP CIS `/nginx-ready`, then run the rolling upgrade under continuous synthetic traffic with zero `5xx` drops.

## Action

Inventory every container image across the NGF and WAF sidecar pods in `{{ ngf_namespace }}`. Apply and verify the emergency `WAFPolicy` virtual patch targeting your external `Gateway` (or `HTTPRoute`), confirm the exploit probe is blocked before upgrading, validate HA/PDB/drain settings against BIG-IP CIS health probing, and execute the rolling Helm upgrade under live synthetic load.

---

## Outcome Verification & Checks

:::test checklist
question: "Goal 1 — When F5 WAF for NGINX is enabled on `NginxProxy`, which two WAF sidecar containers run alongside the NGINX Plus data-plane container inside NGF data-plane pods? (Select 2)"
points: 10
options:
  - "`waf-enforcer`"
  - "`waf-config-mgr`"
  - "`kube-proxy-waf`"
  - "`bigip-as3-compiler`"
correct: [0, 1]
hints:
  - text: "Inspect the container list of the NGF data-plane pod in `{{ ngf_namespace }}` using `kubectl get pods` or `kubectl describe pod`."
    penalty: 2
  - text: "NGF extends each WAF-enabled NGINX Plus pod with `waf-enforcer` (traffic inspection) and `waf-config-mgr` (compiled bundle distribution)."
    penalty: 3
explanation: "WAF-enabled NGF data-plane pods run the NGINX Plus data plane alongside `waf-enforcer` and `waf-config-mgr` sidecars."
:::

:::test multiple-choice
question: "Goal 2 — How does NGF's `WAFPolicy` (`gateway.nginx.org/v1alpha1`) consume an emergency virtual-patch policy for immediate enforcement?"
points: 10
options:
  - "NGF compiles raw XML/JSON WAF policies inside the NGINX worker process at request time"
  - "It references an externally pre-compiled `.tgz` WAF policy bundle (served via HTTP/HTTPS, NGINX Instance Manager, or Policy Lifecycle Manager)"
  - "It embeds the virtual patch directly inside a BIG-IP `Proxy_Protocol_iRule`"
  - "It disables TLS re-encryption between BIG-IP and NGF"
answer: 1
hints:
  - text: "Consider why NGF separates policy compilation from the Kubernetes data plane so pods don't incur heavy compiler CPU overhead."
    penalty: 2
  - text: "`WAFPolicy` fetches a pre-compiled `.tgz` WAF policy bundle via its policy source configuration and distributes it to `waf-config-mgr`."
    penalty: 3
explanation: "NGF does not compile WAF policies in-cluster; `WAFPolicy` references externally compiled `.tgz` bundles distributed by `waf-config-mgr` to `waf-enforcer`."
:::

:::test ordering
question: "Goal 3 — Order the operational sequence to virtual-patch and upgrade WAF-enabled NGF pods behind BIG-IP CIS with zero dropped requests."
points: 10
options:
  - "Verify HA (`replicas >= 2`), `PodDisruptionBudget`, and graceful drain timing exceed BIG-IP CIS `/nginx-ready` probe interval"
  - "Run `helm upgrade` to roll out patched NGF, NGINX Plus, and WAF sidecar images under synthetic load"
  - "Audit all NGF/WAF container images and apply the emergency `WAFPolicy` virtual patch (confirming CVE probe is blocked)"
  - "Verify 100% of data-plane and sidecar containers run patched tags and synthetic traffic shows zero `5xx` errors"
order: [2, 0, 1, 3]
hints:
  - text: "Apply the virtual patch to stop active exploitation first, harden HA/draining before replacing pods, then upgrade and verify."
    penalty: 2
  - text: "Audit & apply `WAFPolicy` virtual patch → Harden HA/PDB/drain timing → Execute `helm upgrade` → Verify patched images and zero `5xx` drops."
    penalty: 3
explanation: "Virtual patching buys immediate protection; HA, PDB, and drain alignment prevent BIG-IP from routing to terminating multi-container pods during the rolling upgrade."
:::

:::validation
title: "Check Your Work — WAF Virtual Patch & Zero-Downtime Upgrade"
checks:
  - label: "All NGF control-plane, NGINX Plus, waf-enforcer, and waf-config-mgr containers match patched image versions"
    resource: ngf-waf-patched-images
    expected: "patched"
  - label: "Emergency WAFPolicy reports Accepted=True and blocks the CVE probe with HTTP 403"
    resource: waf-virtual-patch-403
    expected: "403"
  - label: "HA replicas >= 2, PDB active, and continuous load log records 0 dropped/5xx requests during rollout"
    resource: waf-upgrade-zero-drops
    expected: "0-errors"
:::
