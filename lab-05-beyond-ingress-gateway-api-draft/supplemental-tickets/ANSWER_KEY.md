# Supplemental NGINX WAF Tickets (`6a`, `7a`, `8a`, `10a`) — Answer Key & Hints Guide

> **Scope:** Optional / supplemental WAF-enabled variants of Scenarios `06`, `07`, `08`, and `10` for **F5 WAF for NGINX** (NGINX Plus + `waf-enforcer` + `waf-config-mgr` + NGF `WAFPolicy`).  
> **Scoring Policy:** Matches Lab 5 core standards — **30 points per ticket** (3 × 10-point `:::test` checks; Hint 1 `-2` pts → `8`, Hint 2 `-3` pts → `5`; `:::validation` blocks are informational `0` pts under `provider.type: none`).

---

## Quick Reference Summary Table

| Ticket | Question / Check Topic | Type | Hints Available | Correct Selection / Accepted Answer | Max Pts |
| :--- | :--- | :---: | :---: | :--- | :---: |
| **6a – WAF Virtual Patching** | Q1: NGF WAF sidecar containers | Checklist | 2 (-2 pt, -3 pt) | Options 1, 2: `waf-enforcer`, `waf-config-mgr` | 10 |
| | Q2: How `WAFPolicy` loads rules | MC | 2 (-2 pt, -3 pt) | Option 2: References externally pre-compiled `.tgz` WAF policy bundle | 10 |
| | Q3: Virtual-patch & upgrade order | Ordering | 2 (-2 pt, -3 pt) | 1. Audit & apply `WAFPolicy` virtual patch &rarr; 2. Verify HA/PDB/drain &rarr; 3. Run `helm upgrade` &rarr; 4. Verify patched tags & zero `5xx` | 10 |
| **7a – WAF L7 & Scrapers** | Q1: Why `WAFPolicy` replaces `SnippetsFilter` | MC | 2 (-2 pt, -3 pt) | Option 2: Declarative Gateway API `targetRefs` attachment without raw `nginx.conf` snippets | 10 |
| | Q2: Real-IP WAF blocking prerequisites | Checklist | 2 (-2 pt, -3 pt) | Options 1, 2: `NginxProxy` `rewriteClientIP` (`ProxyProtocol`), blocking `WAFPolicy` on `rag-api` | 10 |
| | Q3: HTTP codes for SQLi vs burst | Free-Resp | 2 (-2 pt, -3 pt) | Keywords (min 2): `403`, `429` | 10 |
| **8a – WAF GitOps Guardrails** | Q1: PR #419 security/WAF defects | Checklist | 2 (-2 pt, -3 pt) | Options 1, 2, 3: Wildcard/class, transparent/unapproved `WAFPolicy` downgrade, insecure listener TLS | 10 |
| | Q2: Why route-level `WAFPolicy` needs guardrails | MC | 2 (-2 pt, -3 pt) | Option 1: Inherited attachment allows route-level `WAFPolicy` to override/weaken Gateway baseline | 10 |
| | Q3: Status conditions reporting `True` | Free-Resp | 2 (-2 pt, -3 pt) | Keywords (min 2): `Accepted`, `ResolvedRefs` | 10 |
| **10a – WAF AI Inspection** | Q1: Keeping `ClientSettingsPolicy` with `WAFPolicy` | MC | 2 (-2 pt, -3 pt) | Option 1: Drops `2 MB` payloads early (`413`) before `waf-enforcer` or GPU pods process them | 10 |
| | Q2: Avoiding RAG/SSE false positives | Checklist | 2 (-2 pt, -3 pt) | Options 1, 2: Route-scoped AI/JSON-tuned `WAFPolicy`, isolate/keep `/api/v1/stream` unbuffered | 10 |
| | Q3: Status codes for size, WAF, burst | Free-Resp | 2 (-2 pt, -3 pt) | Keywords (min 3): `413`, `403`, `429` | 10 |

---

## Detailed Answers, Hints & Validation Checks

### Ticket 6a: Virtual Patching & Multi-Container Upgrades with F5 WAF for NGINX (30 pts)

> **Persona**: DevSecOps Engineer

* **Test 1 (Checklist — 10 pts)**: Options `[0, 1]` (`waf-enforcer`, `waf-config-mgr`)
  * **Hint 1** (-2 pts): Inspect the container list of the NGF data-plane pod in `{{ ngf_namespace }}` using `kubectl get pods` or `kubectl describe pod`.
  * **Hint 2** (-3 pts): NGF extends each WAF-enabled NGINX Plus pod with `waf-enforcer` (traffic inspection) and `waf-config-mgr` (compiled bundle distribution).
* **Test 2 (Multiple-choice — 10 pts)**: Option `1` (`It references an externally pre-compiled .tgz WAF policy bundle (served via HTTP/HTTPS, NGINX Instance Manager, or Policy Lifecycle Manager)`)
  * **Hint 1** (-2 pts): Consider why NGF separates policy compilation from the Kubernetes data plane so pods don't incur heavy compiler CPU overhead.
  * **Hint 2** (-3 pts): `WAFPolicy` fetches a pre-compiled `.tgz` WAF policy bundle via its policy source configuration and distributes it to `waf-config-mgr`.
* **Test 3 (Ordering — 10 pts)**: `[2, 0, 1, 3]`
  1. `Audit all NGF/WAF container images and apply the emergency WAFPolicy virtual patch (confirming CVE probe is blocked)`
  2. `Verify HA (replicas >= 2), PodDisruptionBudget, and graceful drain timing exceed BIG-IP CIS /nginx-ready probe interval`
  3. `Run helm upgrade to roll out patched NGF, NGINX Plus, and WAF sidecar images under synthetic load`
  4. `Verify 100% of data-plane and sidecar containers run patched tags and synthetic traffic shows zero 5xx errors`
  * **Hint 1** (-2 pts): Apply the virtual patch to stop active exploitation first, harden HA/draining before replacing pods, then upgrade and verify.
  * **Hint 2** (-3 pts): Audit & apply `WAFPolicy` virtual patch &rarr; Harden HA/PDB/drain timing &rarr; Execute `helm upgrade` &rarr; Verify patched images and zero `5xx` drops.

---

### Ticket 7a: Replacing Brittle Snippets with F5 WAF for NGINX Against Scrapers & L7 Attacks (30 pts)

> **Persona**: SecOps Engineer

* **Test 1 (Multiple-choice — 10 pts)**: Option `1` (`WAFPolicy uses Kubernetes-native Policy Attachment (targetRefs) to apply pre-compiled L7 security bundles without injecting raw, unvalidated nginx.conf snippets`)
  * **Hint 1** (-2 pts): Compare an operator escape hatch injecting raw NGINX directives against a declarative Gateway API policy resource.
  * **Hint 2** (-3 pts): `WAFPolicy` uses `targetRefs` to attach compiled F5 WAF for NGINX protection to a `Gateway` or `HTTPRoute` without raw `SnippetsFilter` directives.
* **Test 2 (Checklist — 10 pts)**: Options `[0, 1]` (`NginxProxy configured with rewriteClientIP...`, `WAFPolicy attached to the rag-api HTTPRoute...`)
  * **Hint 1** (-2 pts): Think about what preserves client identity behind BIG-IP NAT, and what enables blocking WAF enforcement on the API route.
  * **Hint 2** (-3 pts): `NginxProxy.spec.rewriteClientIP` restores the true client IP for both NGINX and WAF logs, while a blocking `WAFPolicy` returns `403` on violations.
* **Test 3 (Free-response — 10 pts)**: Keywords (`min_keywords: 2`): `403`, `429`
  * **Hint 1** (-2 pts): Distinguish a security policy block from a rate-limit threshold rejection.
  * **Hint 2** (-3 pts): WAF violation blocks return HTTP `403`, while `RateLimitPolicy` burst rejections return HTTP `429`.

---

### Ticket 8a: Enforcing GitOps Policy-as-Code Guardrails for WAFPolicy & Gateway API (30 pts)

> **Persona**: DevSecOps Engineer

* **Test 1 (Checklist — 10 pts)**: Options `[0, 1, 2]` (Wildcard/GatewayClass, transparent/unapproved `WAFPolicy` bundle downgrade, insecure TLS listener override)
  * **Hint 1** (-2 pts): Review the CI failure report for both Gateway API routing defects and `WAFPolicy` inheritance/bundle violations.
  * **Hint 2** (-3 pts): Fix `hostnames: ["*"]`, the `GatewayClass`, the TLS listener override, and point `WAFPolicy` to the approved blocking bundle URL/source.
* **Test 2 (Multiple-choice — 10 pts)**: Option `0` (`Because WAFPolicy follows Gateway API inherited attachment, meaning an app-team route-level WAFPolicy can override or weaken the Gateway baseline for that route`)
  * **Hint 1** (-2 pts): Think about how Gateway API inherited policy attachment resolves conflicts between a parent `Gateway` policy and a child `HTTPRoute` policy.
  * **Hint 2** (-3 pts): In NGF, a `WAFPolicy` attached to an `HTTPRoute` overrides the `Gateway`-level `WAFPolicy` for that route unless restricted by policy-as-code or RBAC.
* **Test 3 (Free-response — 10 pts)**: Keywords (`min_keywords: 2`): `Accepted`, `ResolvedRefs`
  * **Hint 1** (-2 pts): Inspect `kubectl describe httproute` and `kubectl describe wafpolicy` after applying the remediated PR.
  * **Hint 2** (-3 pts): `WAFPolicy` and `HTTPRoute` confirm acceptance via `Accepted=True`, and cross-namespace `backendRefs` confirm resolution via `ResolvedRefs=True`.

---

### Ticket 10a: Inspecting AI Prompts & Protecting RAG Inference with F5 WAF for NGINX (30 pts)

> **Persona**: AI Engineer

* **Test 1 (Multiple-choice — 10 pts)**: Option `0` (`Because ClientSettingsPolicy rejects multi-megabyte payloads early at NGINX (413) before waf-enforcer inspects body content or GPU pods allocate memory`)
  * **Hint 1** (-2 pts): Think about defense-in-depth ordering: size rejection vs. deep L7 payload inspection.
  * **Hint 2** (-3 pts): Enforcing `ClientSettingsPolicy` (`body.maxSize`) drops oversized `2 MB` requests with `413` immediately at NGINX, shielding both the WAF enforcer and GPU pods.
* **Test 2 (Checklist — 10 pts)**: Options `[0, 1]` (Route-scoped AI/JSON-tuned `WAFPolicy`, keep `/api/v1/stream` isolated from WAF buffering with `ProxySettingsPolicy`)
  * **Hint 1** (-2 pts): Consider why natural-language code prompts trigger generic WAF rules and how `WAFPolicy` scoping protects SSE streaming.
  * **Hint 2** (-3 pts): Route-scoping `WAFPolicy` with an AI-tuned JSON bundle avoids false positives on benign prompts and avoids interfering with `/api/v1/stream`.
* **Test 3 (Free-response — 10 pts)**: Keywords (`min_keywords: 3`): `413`, `403`, `429`
  * **Hint 1** (-2 pts): Match each control—body size limit, WAF block, and rate limit—to its standard HTTP response code.
  * **Hint 2** (-3 pts): `ClientSettingsPolicy` returns `413`, `WAFPolicy` returns `403`, and `RateLimitPolicy` returns `429`.
