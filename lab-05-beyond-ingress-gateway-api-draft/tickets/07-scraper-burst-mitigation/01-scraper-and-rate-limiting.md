---
title: "Mitigating Automated Scrapers & Burst Abuse Across BIG-IP CIS and NGF"
type: ticket
points: 30
---

**Persona:** SecOps Engineer

:::terminal
title: "Live NGF & Backend Access Log Sample"
prompt: ""
---
[WARN] 10.244.1.18 - "POST /api/v1/query" 200 "rag-scraper/1.0" (480 req/min)
[WARN] 10.244.1.18 - "POST /api/v1/query" 200 "rag-scraper/1.0" (492 req/min)
[ERR]  rag-api-v1 worker pool saturated (queue depth: 94%)
:::

## Situation

Automated scrapers using `User-Agent: rag-scraper/1.0` and bursty unauthenticated scripts are hammering `/api/v1/query`, exhausting backend workers. Notice two architectural traps: if you attach a rate limit globally to the `Gateway`, normal static `/rag/` assets get throttled; and if NGF keys rate limits on BIG-IP's internal SNAT IP rather than the preserved real client IP, one abusive client will lock out all legitimate users.

## Mission Goals

1. **Block Known Scraper Signatures:** Reject requests carrying `User-Agent: rag-scraper/1.0` with HTTP `403` before they reach `rag-api` backend pods.
2. **Enforce Client-IP-Keyed API Rate Limiting:** Attach an NGF `RateLimitPolicy` scoped specifically to the `rag-api` `HTTPRoute` and keyed on the preserved real client IP so abusive bursts return `429 Too Many Requests` without throttling static `/rag/` assets.
3. **Preserve Legitimate User Experience:** Tune rate and burst thresholds so concurrent compliant browser sessions receive `200` while abusive bursts from Client A are throttled without impacting Client B.

## Action

Configure signature-based rejection for `rag-scraper/1.0` across your CIS/NGF edge-to-route policy, deploy an NGF `RateLimitPolicy` targeting `rag-api` `HTTPRoute` with a client-IP-aware key, and test compliant traffic, bad-signature traffic, and concurrent multi-client bursts against `https://{{ bigip_vip }}`.

---

## Outcome Verification & Checks

:::test multiple-choice
question: "Goal 1 — What HTTP status code should the proxy/fabric layer return when rejecting known abusive `User-Agent: rag-scraper/1.0` requests before they reach backend pods?"
points: 10
options:
  - "200 OK"
  - "302 Found"
  - "403 Forbidden"
  - "500 Internal Server Error"
answer: 2
hints:
  - text: "Choose the standard HTTP client-error status indicating policy rejection rather than an upstream server crash."
    penalty: 2
  - text: "Configure the rule/policy matching `User-Agent: rag-scraper/1.0` to return `403`."
    penalty: 3
explanation: "Returning `403 Forbidden` cleanly blocks known malicious signatures at the proxy/fabric tier without hitting application pods."
:::

:::test checklist
question: "Goal 2 — Which two NGF `RateLimitPolicy` design choices prevent collateral outages for legitimate users and static `/rag/` pages? (Select 2)"
points: 10
options:
  - "Target `RateLimitPolicy` (`targetRefs`) specifically at the `rag-api` `HTTPRoute` instead of the shared `Gateway`"
  - "Key the rate limit on the preserved real client IP (from `NginxProxy` client-IP rewriting) rather than the upstream BIG-IP SNAT IP"
  - "Set rate limit to 1 request per minute globally across all paths"
  - "Disable health checks on `/nginx-ready`"
correct: [0, 1]
hints:
  - text: "Think about scope (`Gateway` vs. `HTTPRoute`) and client identity behind an upstream BIG-IP ADC."
    penalty: 2
  - text: "Targeting `rag-api` `HTTPRoute` leaves `/rag/` untouched, and using the preserved client IP prevents one abuser behind BIG-IP SNAT from triggering 429s for everyone."
    penalty: 3
explanation: "Route-scoped `RateLimitPolicy` plus preserved client-IP keying isolates abuse to the offending caller on the API route only."
:::

:::test free-response
question: "Goal 3 — During the concurrent multi-client burst test, which HTTP status code does Client A receive once it exceeds the burst limit while Client B continues receiving `200`?"
points: 10
keywords:
  - "429"
min_keywords: 1
hints:
  - text: "Check the standard HTTP status code returned by NGINX / NGF `RateLimitPolicy` when a client exceeds its configured request rate."
    penalty: 2
  - text: "Observe the curl output from Client A's 30-request burst: initial permitted requests return `200`, followed by HTTP `429`."
    penalty: 3
explanation: "NGF `RateLimitPolicy` rejects excess requests from the offending client with `429 Too Many Requests` while other clients stay at `200`."
:::

:::validation
title: "Check Your Work — Scraper & Burst Protection"
checks:
  - label: "Standard browser requests to /api/v1/query and /rag/ return HTTP 200"
    type: probe
    resource: /verify/t07/rag-normal-200
    expected: "200"
  - label: "Requests with User-Agent: rag-scraper/1.0 are blocked with HTTP 403"
    type: probe
    resource: /verify/t07/rag-scraper-403
    expected: "200"
  - label: "Client A 30-request burst triggers HTTP 429 while Client B and /rag/ remain at 200"
    type: probe
    resource: /verify/t07/burst-429-isolated
    expected: "200"
:::
