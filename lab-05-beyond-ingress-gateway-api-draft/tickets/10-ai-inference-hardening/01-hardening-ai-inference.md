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
`vllm-qwen3-32b` inference pods experienced two OOM / saturation incidents during stress testing:
- Callers submitted `2 MB+` context payloads to `/v1/completions`.
- Unthrottled bursts and offline `batch` jobs (`x-gateway-inference-objective: batch`) flooded the saturated `InferencePool`, and `FailOpen` still forwarded sheddable requests to overloaded pods instead of preserving capacity for `premium` users.
- Security testing also discovered `/v1/models/internal` (LoRA adapter & telemetry metadata) is externally reachable.
:::

## Situation

GPU inference pods are expensive and memory-bound; letting oversized prompts pass NGF wastes memory at both the Endpoint Picker (`endpoint-picker-shim`) and model pods. Meanwhile, protecting interactive `premium` users requires pairing NGF request-rate limits (`RateLimitPolicy`) with GAIE `InferenceObjective` priority and `FailClose` enforcement so sheddable `batch` traffic is actually dropped under saturation, and internal model-management paths must stay unreachable from the external BIG-IP VIP.

## Mission Goals

1. **Reject Oversized Payloads at NGF:** Attach an NGF `ClientSettingsPolicy` enforcing bounded request body sizes (e.g., `64k`–`128k`) so `2 MB` prompts fail fast with HTTP `413` at NGF without ever reaching the EPP or backend model pods.
2. **Enforce Tiered Rate Limits & Priority Load Shedding:** Pair route-scoped NGF `RateLimitPolicy` burst controls (`429`) with GAIE `InferenceObjective` priorities (`premium` `> 0`, `batch` `< 0`) and `InferencePool` `failureMode: FailClose` so saturated pools drop `batch` jobs while serving `premium` queries.
3. **Lock Down Internal Model Paths:** Block external access to `/v1/models/internal` at the `HTTPRoute` / policy layer (`403` or `404`).

## Action

Configure `ClientSettingsPolicy`, `RateLimitPolicy`, `InferenceObjective` (`premium` and `batch`), `InferencePool` `failureMode: FailClose`, and strict `HTTPRoute` path/filter rules across the AI inference routes in `{{ rag_namespace }}`. Validate with valid `2 KB` prompts, `2 MB` oversized payloads (checking model pod and EPP logs to prove zero hits), burst traffic, `x-gateway-inference-objective: batch` vs. `premium` requests under saturation, and `/v1/models/internal` probes via `https://{{ bigip_vip }}`.

---

## Outcome Verification & Checks

:::test multiple-choice
question: "Goal 1 — Which NGF policy resource rejects oversized 2 MB prompt payloads with `413 Payload Too Large` at the NGINX proxy layer before touching the Endpoint Picker or GPU pods?"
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
explanation: "`ClientSettingsPolicy` enforces `client_max_body_size` inside NGINX so oversized payloads return `413` before hitting `endpoint-picker-shim`, the EPP, or GPU workers."
:::

:::test free-response
question: "Goal 2 — Alongside route-scoped `RateLimitPolicy`, which GAIE resource kind defines `premium` (`priority: 10`) vs. sheddable `batch` (`priority: -10`) traffic, and which `InferencePool` `failureMode` enforces dropping sheddable requests instead of falling back to round-robin?"
points: 10
keywords:
  - InferenceObjective
  - FailClose
min_keywords: 2
hints:
  - text: "Check the GAIE CRD targeted by the `x-gateway-inference-objective` header, and compare `FailOpen` vs. `FailClose` under `InferencePool.spec.endpointPickerRef`."
    penalty: 2
  - text: "Create `InferenceObjective` resources for `premium` (`10`) and `batch` (`-10`), and set `failureMode: FailClose` on the `InferencePool` so NGINX does not fall back to `random two least_conn`."
    penalty: 3
explanation: "`InferenceObjective` assigns priority so the EPP sheds negative-priority `batch` requests during saturation, and `failureMode: FailClose` stops NGINX from falling back to its default pool upstream."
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
title: "Check Your Work — AI Inference Hardening & Load Shedding"
checks:
  - label: "Valid 2 KB prompt returns HTTP 200 and 2 MB payload returns HTTP 413 with zero model pod log entries"
    type: probe
    resource: /verify/t10/ai-valid-200-oversized-413
    expected: "200"
  - label: "Burst requests trigger 429 via RateLimitPolicy and saturated pool drops batch InferenceObjective (FailClose) while premium returns 200"
    type: probe
    resource: /verify/t10/ai-ratelimit-and-load-shedding
    expected: "200"
  - label: "External curl to /v1/models/internal returns 403 or 404"
    type: probe
    resource: /verify/t10/ai-internal-models-blocked
    expected: "200"
:::
