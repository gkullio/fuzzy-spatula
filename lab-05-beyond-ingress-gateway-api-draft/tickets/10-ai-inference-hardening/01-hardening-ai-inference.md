---
title: "Hardening AI Inference Endpoints Against Oversized Prompts & Token Exhaustion"
type: ticket
points: 30
---

**Persona:** AI Engineer

:::alert
severity: critical
source: GPU Inference Telemetry
---
`llm-pro` GPU pods experienced two OOM crashes during stress testing:
- Callers submitted `2 MB+` context payloads to `/api/v1/chat`.
- Unthrottled concurrent bursts flooded `llm-pro` without affecting `llm-fast` budgets.
- Security testing also discovered `/v1/models/internal` (LoRA & telemetry metadata) is externally reachable.
:::

## Situation

LLM inference pods are expensive and memory-bound; letting oversized requests reach the application container wastes GPU memory even if the app rejects them. Meanwhile, `llm-pro` needs much tighter concurrency/rate protection than `llm-fast`, and internal model-management paths must never be reachable from the external BIG-IP VIP.

## Mission Goals

1. **Reject Oversized Payloads at NGF:** Attach an NGF `ClientSettingsPolicy` enforcing bounded request body sizes (e.g., `64k`–`128k`) so `2 MB` prompts fail fast with HTTP `413` at NGF without ever reaching backend GPU pods.
2. **Tiered AI Rate Limiting:** Apply a stricter NGF `RateLimitPolicy` on `llm-pro` inference routes so rapid bursts return `429` while normal `llm-fast` queries continue returning `200`.
3. **Lock Down Internal Model Paths:** Block external access to `/v1/models/internal` at the `HTTPRoute` / policy layer (`403` or `404`).

## Action

Configure `ClientSettingsPolicy`, tiered `RateLimitPolicy`, and strict `HTTPRoute` path/filter rules across the AI inference routes in `{{ rag_namespace }}`. Validate with valid 2 KB prompts, 2 MB oversized payloads (checking backend pod logs to prove zero hits), `llm-pro` bursts, and `/v1/models/internal` probes.

---

## Outcome Verification & Checks

:::test multiple-choice
question: "Goal 1 — Which NGF policy resource rejects oversized 2 MB prompt payloads with `413 Payload Too Large` at the NGINX proxy layer before touching GPU pods?"
points: 10
options:
  - "UpstreamSettingsPolicy"
  - "ClientSettingsPolicy (`body.maxSize`)"
  - "BackendTLSPolicy"
  - "ReferenceGrant"
answer: 1
hints:
  - text: "Think about which NGF policy governs client-to-proxy request limits such as maximum request body size."
    penalty: 2
  - text: "Use `ClientSettingsPolicy` with `spec.body.maxSize` (e.g. `128k`) attached to the inference `Gateway` or `HTTPRoute`."
    penalty: 3
explanation: "`ClientSettingsPolicy` enforces `client_max_body_size` inside NGINX so oversized payloads return `413` before hitting GPU workers."
:::

:::test free-response
question: "Goal 2 — How should `RateLimitPolicy` attachments be structured so `llm-pro` (`X-Model-Tier: pro`) enforces a stricter burst ceiling (`429`) than `llm-fast` (`200`)?"
points: 10
keywords:
  - HTTPRoute
  - llm-pro
  - RateLimitPolicy
min_keywords: 2
hints:
  - text: "Consider attaching separate rate-limit policies per route/tier rather than a single global policy."
    penalty: 2
  - text: "Target a dedicated `RateLimitPolicy` with tighter request thresholds specifically at the `llm-pro` `HTTPRoute` (separate from `llm-fast`)."
    penalty: 3
explanation: "Separate `HTTPRoute`-targeted `RateLimitPolicy` objects let AI teams protect scarce `llm-pro` GPUs without throttling high-throughput `llm-fast` requests."
:::

:::test checklist
question: "Goal 3 — Which two actions verify that `/v1/models/internal` is properly protected and oversized prompts never reach the GPU pod? (Select 2)"
points: 10
options:
  - "External curl to `/v1/models/internal` returns `403` or `404`"
  - "Backend LLM pod logs show zero entries when a 2 MB payload triggers `413` at NGF"
  - "Enabling `allowAll` wildcard paths on the external `HTTPRoute`"
  - "Exposing `/v1/models/internal` with HTTP 200 on the public VIP"
correct: [0, 1]
hints:
  - text: "Verify both the external HTTP response code and the absence of backend pod processing for blocked/oversized requests."
    penalty: 2
  - text: "Confirm `/v1/models/internal` returns `403`/`404` externally and check `kubectl logs` on the LLM pod after sending the 2 MB `413` test."
    penalty: 3
explanation: "True edge/fabric enforcement blocks internal paths externally and rejects oversized payloads at NGF before the LLM pod logs a request."
:::

:::validation
title: "Check Your Work — AI Inference Hardening"
checks:
  - label: "Valid 2 KB prompt to /api/v1/chat returns HTTP 200"
    resource: ai-valid-2kb-200
    expected: "200"
  - label: "2 MB payload returns HTTP 413 at NGF with zero backend LLM pod log entries"
    resource: ai-oversized-413
    expected: "413"
  - label: "15-request burst to llm-pro triggers 429 while llm-fast stays 200, and /v1/models/internal returns 403/404"
    resource: ai-pro-429-internal-blocked
    expected: "pass"
:::
