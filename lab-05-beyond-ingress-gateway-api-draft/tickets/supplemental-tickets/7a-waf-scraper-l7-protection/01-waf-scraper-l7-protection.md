---
title: "Replacing Brittle Snippets with F5 WAF for NGINX Against Scrapers & L7 Attacks"
type: ticket
points: 30
---

**Persona:** SecOps Engineer

:::terminal
title: "Live NGF & WAF Security Telemetry"
prompt: ""
---
[WARN] 10.244.1.18 - "POST /api/v1/query" 200 "rag-scraper/1.0" (480 req/min)
[WARN] 198.51.100.44 - "GET /api/v1/query?q=' OR 1=1--" 200 "Mozilla/5.0"
[ERR]  SnippetsFilter regex bypassed by malformed query payload; rag-api-v1 workers degraded
:::

## Situation

A simple `SnippetsFilter` checking `User-Agent: rag-scraper/1.0` leaves `/api/v1/query` exposed to SQL injection, XSS, and malformed L7 payloads—and forces platform operators to maintain raw `nginx.conf` `if` blocks. Because F5 WAF for NGINX is enabled on NGF (`waf-enforcer` + `waf-config-mgr`) and real client IPs are preserved from BIG-IP via `NginxProxy` (`rewriteClientIP`), you can replace the brittle snippet with a declarative `WAFPolicy` while keeping your route-scoped `RateLimitPolicy` active.

## Mission Goals

1. **Migrate from `SnippetsFilter` to `WAFPolicy`:** Remove the `SnippetsFilter` user-agent workaround from the `rag-api` `HTTPRoute` and attach an NGF `WAFPolicy` (`gateway.nginx.org/v1alpha1`) referencing the API security bundle.
2. **Block Scrapers & OWASP L7 Attacks with Real Client Attribution:** Verify that both `User-Agent: rag-scraper/1.0` and L7 injection payloads (`' OR 1=1--`, `<script>`) return `403` with WAF telemetry logging the real preserved client IP (not BIG-IP's SNAT IP).
3. **Combine WAF with Scoped Burst Protection:** Keep a route-scoped `RateLimitPolicy` keyed on `$binary_remote_addr` active on `rag-api` so Client A bursts return `429` while Client B and static `/rag/` assets continue returning `200`.

## Action

Detach the legacy `SnippetsFilter` from `rag-api`, deploy and attach the `WAFPolicy` targeting `rag-api` `HTTPRoute` (or inherited from `Gateway`), confirm `RateLimitPolicy` remains scoped to `rag-api` using the `NginxProxy`-rewritten client IP, and test normal queries, scraper headers, SQLi/XSS payloads, and concurrent bursts through `https://{{ bigip_vip }}`.

---

## Outcome Verification & Checks

:::test multiple-choice
question: "Goal 1 — Why does attaching a `WAFPolicy` (`targetRefs`) replace `SnippetsFilter` cleanly in a multi-team Gateway API architecture?"
points: 10
options:
  - "`WAFPolicy` disables `NginxProxy` client-IP rewriting so all users share one IP"
  - "`WAFPolicy` uses Kubernetes-native Policy Attachment (`targetRefs`) to apply pre-compiled L7 security bundles without injecting raw, unvalidated `nginx.conf` snippets"
  - "`SnippetsFilter` automatically compiles OWASP Top 10 signature sets"
  - "`WAFPolicy` runs only on BIG-IP CIS and bypasses NGF completely"
answer: 1
hints:
  - text: "Compare an operator escape hatch injecting raw NGINX directives against a declarative Gateway API policy resource."
    penalty: 2
  - text: "`WAFPolicy` uses `targetRefs` to attach compiled F5 WAF for NGINX protection to a `Gateway` or `HTTPRoute` without raw `SnippetsFilter` directives."
    penalty: 3
explanation: "`WAFPolicy` provides declarative, Gateway API-aligned L7 security attachment while avoiding fragile raw `nginx.conf` snippets."
:::

:::test checklist
question: "Goal 2 — Which two conditions are required so F5 WAF for NGINX blocks attacks on `/api/v1/query` while recording the attacker's true IP instead of BIG-IP's SNAT IP? (Select 2)"
points: 10
options:
  - "`NginxProxy` configured with `rewriteClientIP` (`ProxyProtocol` + BIG-IP `Proxy_Protocol_iRule`) so NGF restores the real client IP"
  - "`WAFPolicy` attached to the `rag-api` `HTTPRoute` (or inherited from `Gateway`) with a blocking enforcement bundle"
  - "Setting `WAFPolicy` enforcement to `transparent` mode across all routes"
  - "Attaching `RateLimitPolicy` to the entire `Gateway` without `rewriteClientIP`"
correct: [0, 1]
hints:
  - text: "Think about what preserves client identity behind BIG-IP NAT, and what enables blocking WAF enforcement on the API route."
    penalty: 2
  - text: "`NginxProxy.spec.rewriteClientIP` restores the true client IP for both NGINX and WAF logs, while a blocking `WAFPolicy` returns `403` on violations."
    penalty: 3
explanation: "Client-IP preservation via `NginxProxy` ensures accurate source attribution in WAF logs, and a blocking `WAFPolicy` rejects signatures and OWASP payloads with `403`."
:::

:::test free-response
question: "Goal 3 — When testing `https://{{ bigip_vip }}` after attaching `WAFPolicy` and `RateLimitPolicy` to `rag-api`, what HTTP status codes should be returned for (a) an OWASP SQLi probe and (b) Client A exceeding the burst threshold?"
points: 10
keywords:
  - "403"
  - "429"
min_keywords: 2
hints:
  - text: "Distinguish a security policy block from a rate-limit threshold rejection."
    penalty: 2
  - text: "WAF violation blocks return HTTP `403`, while `RateLimitPolicy` burst rejections return HTTP `429`."
    penalty: 3
explanation: "F5 WAF for NGINX rejects L7 violations and malicious signatures with `403 Forbidden`, while NGF `RateLimitPolicy` throttles excessive bursts with `429 Too Many Requests`."
:::

:::validation
title: "Check Your Work — WAF L7 & Burst Protection"
checks:
  - label: "Legacy SnippetsFilter removed; WAFPolicy Accepted=True on rag-api"
    resource: waf-policy-accepted
    expected: "True"
  - label: "Scraper User-Agent and SQLi/XSS probes blocked with HTTP 403 logging real client IP"
    resource: waf-l7-block-403
    expected: "403"
  - label: "Client A burst triggers HTTP 429 while Client B and /rag/ remain at HTTP 200"
    resource: burst-429-isolated
    expected: "429"
:::
