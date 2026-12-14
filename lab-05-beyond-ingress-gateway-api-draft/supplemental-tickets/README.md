# Supplemental Tickets — F5 WAF for NGINX (`6a`, `7a`, `8a`, `10a`)

This directory holds **supplemental WAF-enabled tickets** (`6a`, `7a`, `8a`, `10a`) designed as optional drop-in variants or extensions for Scenarios `06`, `07`, `08`, and `10` when running **NGINX Gateway Fabric (NGF)** with **F5 WAF for NGINX** (formerly NGINX App Protect WAF).

The primary 10-ticket lab in [`../tickets/`](../tickets/) remains untouched so the default open-source NGF + BIG-IP CIS delivery footprint is preserved.

---

## Included Supplemental Tickets

| Folder | Replaces / Extends | Persona | Focus |
|---|---|---|---|
| `6a-waf-virtual-patching-cve/` | Scenario `06` | DevSecOps Engineer | Emergency `WAFPolicy` virtual patch (`.tgz` bundle) + multi-container rolling upgrade (`NGINX Plus`, `waf-enforcer`, `waf-config-mgr`) behind BIG-IP CIS |
| `7a-waf-scraper-l7-protection/` | Scenario `07` | SecOps Engineer | Replacing `SnippetsFilter` with declarative NGF `WAFPolicy` (L7 OWASP + scraper `403`) + real client-IP attribution + `RateLimitPolicy` (`429`) |
| `8a-waf-gitops-guardrails/` | Scenario `08` | DevSecOps Engineer | GitOps policy-as-code guardrails blocking `WAFPolicy` `transparent` downgrades / unapproved bundle sources alongside `ReferenceGrant` and Gateway API rules |
| `10a-waf-ai-payload-inspection/` | Scenario `10` | AI Engineer | Layering AI/JSON-tuned `WAFPolicy` (`403`) with `ClientSettingsPolicy` (`413`) and tiered `RateLimitPolicy` (`429`) without breaking benign RAG prompts or SSE streaming |

---

## Infrastructure Prerequisites (Beyond `infrastructure-test.md`)

Running `6a`, `7a`, `8a`, and `10a` live requires additional cluster setup beyond the open-source baseline in [`../../infrastructure-test.md`](../../infrastructure-test.md):

1. **NGINX Plus + App Protect Data-Plane Image:** Built or entitled with `app-protect-module-plus` and valid subscription credentials.
2. **NGF `NginxProxy` WAF Enabled:** `spec.waf.enable: true` (spawns `waf-enforcer` and `waf-config-mgr` sidecars per NGF data-plane pod; budget extra worker RAM/CPU).
3. **Pre-Compiled `.tgz` WAF Bundles:** Served via HTTP/HTTPS bundle server, NGINX Instance Manager, or Policy Lifecycle Manager (PLM) for `WAFPolicy` (`gateway.nginx.org/v1alpha1`) references.

---

## Validating or Previewing Supplemental Tickets

You can validate these tickets independently without altering the main lab manifest by checking them with a temporary `tickets_dir` or swapping them into `tickets/` when building a WAF-enabled Lab 5 edition. Because `supplemental-tickets/` (and `working-tickets/`) now sit outside `tickets/` at the draft root, `labctl validate` runs directly on `lab-05-beyond-ingress-gateway-api-draft/` without extra exclusions; leave `supplemental-tickets/` and `working-tickets/` out when promoting `tickets/` into `f5-aw-lab-framework/labs/lab-05-beyond-ingress-gateway-api/`.
