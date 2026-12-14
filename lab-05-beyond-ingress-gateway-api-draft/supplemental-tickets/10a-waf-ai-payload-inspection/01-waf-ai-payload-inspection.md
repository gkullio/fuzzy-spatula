---
title: "Inspecting AI Prompts & Protecting RAG Inference with F5 WAF for NGINX"
type: ticket
points: 30
---

**Persona:** AI Engineer

:::alert
severity: critical
source: GPU Inference & AppSec Telemetry
---
`ClientSettingsPolicy` blocks `2 MB` payloads and `RateLimitPolicy` throttles `llm-pro` bursts, but attackers are still hitting `/api/v1/chat` and `/v1/models/internal` inside valid `2 KB` JSON requests:
- Malformed JSON and embedded SQLi/XSS/command-injection probes are reaching `llm-fast` and `llm-pro` workers.
- A naive default WAF bundle deployed earlier caused false-positive `403`s when users asked legitimate RAG questions containing code snippets and disrupted `/api/v1/stream` SSE checks.
:::

## Situation

Size bounds (`ClientSettingsPolicy`) and request rates (`RateLimitPolicy`) are blind to payload *content*. Layering **F5 WAF for NGINX (`WAFPolicy`)** onto the AI inference `HTTPRoute` blocks malformed JSON and L7 exploits at NGF before `endpoint-picker-shim`, the GAIE Endpoint Picker, or GPU (`vllm-sim`) pods ever see them—but LLM prompts frequently contain technical text (quotes, SQL examples, Markdown) that can trigger overly broad signatures. You must deploy an AI-tuned `WAFPolicy` alongside `ClientSettingsPolicy`, tiered `RateLimitPolicy` / `InferenceObjective` priority controls, and external `/v1/models/internal` isolation.

## Mission Goals

1. **Enforce L7 WAF Payload Inspection Alongside `ClientSettingsPolicy`:** Attach an AI-tuned `WAFPolicy` to `/api/v1/chat` so `2 MB` prompts still fail at `413` and `2 KB` malformed JSON or attack payloads fail at `403` with zero backend pod log entries.
2. **Prevent False Positives & Preserve SSE Streaming:** Ensure legitimate 2 KB RAG prompts (including benign technical/code questions) return `200`, SSE `/api/v1/stream` completes past 65s without WAF interference, and `llm-pro` bursts remain throttled at `429`.
3. **Lock Down Internal Model Paths:** Confirm external requests to `/v1/models/internal` are blocked (`403`/`404`) across the `HTTPRoute` and `WAFPolicy` boundary.

## Action

Review the available AI-tuned WAF policy bundle (scoped to JSON validation and high-confidence attack signatures without breaking benign technical prompts) and attach it via `WAFPolicy` to the AI inference route alongside `ClientSettingsPolicy` and `RateLimitPolicy`. Verify `/v1/models/internal` lockdown and test valid prompts, benign code-snippet prompts, malformed JSON/exploit payloads, 2 MB payloads, `llm-pro` bursts, and SSE streaming via `https://{{ bigip_vip }}`.

---

## Outcome Verification & Checks

:::test multiple-choice
question: "Goal 1 — Why should `ClientSettingsPolicy` (`body.maxSize`) remain enforced alongside `WAFPolicy` on `/api/v1/chat`?"
points: 10
options:
  - "Because `ClientSettingsPolicy` rejects multi-megabyte payloads early at NGINX (`413`) before `waf-enforcer` inspects body content or GPU pods allocate memory"
  - "Because `WAFPolicy` disables `body.maxSize` limits automatically"
  - "Because `ClientSettingsPolicy` encrypts backend TLS certificates"
  - "Because `RateLimitPolicy` converts `413` responses into `200`"
answer: 0
hints:
  - text: "Think about defense-in-depth ordering: size rejection vs. deep L7 payload inspection."
    penalty: 2
  - text: "Enforcing `ClientSettingsPolicy` (`body.maxSize`) drops oversized `2 MB` requests with `413` immediately at NGINX, shielding both the WAF enforcer and GPU pods."
    penalty: 3
explanation: "`ClientSettingsPolicy` caps request size upfront (`413`), while `WAFPolicy` inspects compliant-sized payloads for malformed JSON and L7 attacks (`403`)."
:::

:::test checklist
question: "Goal 2 — Which two practices prevent F5 WAF for NGINX from breaking legitimate RAG prompts and SSE streaming on AI routes? (Select 2)"
points: 10
options:
  - "Use a route-scoped `WAFPolicy` with an AI/JSON-tuned policy bundle (excluding false-positive rules for benign technical text) rather than an untuned generic signature set"
  - "Keep `WAFPolicy` scoped cleanly away from `/api/v1/stream` (or verify streaming pass-through) while preserving `ProxySettingsPolicy` unbuffered SSE settings"
  - "Set `ClientSettingsPolicy` `body.maxSize` to `100` bytes"
  - "Route all `llm-fast` and `llm-pro` requests to `/v1/models/internal`"
correct: [0, 1]
hints:
  - text: "Consider why natural-language code prompts trigger generic WAF rules and how `WAFPolicy` scoping protects SSE streaming."
    penalty: 2
  - text: "Route-scoping `WAFPolicy` with an AI-tuned JSON bundle avoids false positives on benign prompts and avoids interfering with `/api/v1/stream`."
    penalty: 3
explanation: "Scoping `WAFPolicy` to `/api/v1/chat` with JSON/signature tuning prevents false positives on technical RAG prompts and keeps SSE streaming fast."
:::

:::test free-response
question: "Goal 3 — After hardening `/api/v1/chat` with `ClientSettingsPolicy`, tiered `RateLimitPolicy`, and `WAFPolicy`, what HTTP status codes should NGF return for (a) an oversized 2 MB payload, (b) a 2 KB malformed JSON / SQLi payload, and (c) an `llm-pro` burst?"
points: 10
keywords:
  - "413"
  - "403"
  - "429"
min_keywords: 3
hints:
  - text: "Match each control—body size limit, WAF block, and rate limit—to its standard HTTP response code."
    penalty: 2
  - text: "`ClientSettingsPolicy` returns `413`, `WAFPolicy` returns `403`, and `RateLimitPolicy` returns `429`."
    penalty: 3
explanation: "Each layer enforces its own boundary at NGF before hitting GPU pods: `413` (oversized), `403` (WAF violation), and `429` (burst limit)."
:::

:::validation
title: "Check Your Work — AI Inference Hardening with WAF"
checks:
  - label: "Valid 2 KB technical RAG prompt returns 200 and SSE /api/v1/stream completes past 65s"
    resource: ai-waf-valid-200
    expected: "200"
  - label: "2 MB payload returns 413 and malformed JSON / SQLi probe returns 403 with zero LLM pod log entries"
    resource: ai-waf-413-403
    expected: "413/403"
  - label: "llm-pro burst triggers 429 (llm-fast stays 200) and /v1/models/internal returns 403/404"
    resource: ai-waf-429-internal-blocked
    expected: "pass"
:::
