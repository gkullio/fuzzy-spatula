---
title: "AI-Aware Traffic Routing & Streaming Optimization with NGINX Gateway Fabric"
type: ticket
points: 30
---

**Persona:** AI Engineer

:::chat
channel: "#ai-rag-platform"
---
- from: "Frontend AI Lead"
  time: "14:05"
  text: "Users see a 60-second hang then a blank dump—or a `504`—on `/api/v1/stream`. Tokens aren't streaming incrementally!"
- from: "ML Infra"
  time: "14:07"
  text: "Also, `/v1/completions` is still hitting a plain Kubernetes `Service` (`random two least_conn`)—shared system prompts aren't sticking to cached pods, overloaded pod `vllm-qwen3-32b-hot` is causing 3s tail spikes, and concurrent bursts take extra handshake overhead."
:::

## Situation

Your RAG application exposes `/api/v1/stream` for real-time Server-Sent Events (SSE) token delivery and `/v1/completions` backed by multi-replica vLLM simulator pods (`vllm-qwen3-32b`, serving base model `Qwen/Qwen3-32B` and LoRA adapter `food-review-1`, plus a degraded/hot pod reporting high queue depth and 95% KV-cache utilization). Default reverse-proxy settings buffer upstream chunks and enforce a 60-second read timeout, while plain Kubernetes `Service` load balancing is blind to JSON prompt prefixes, KV-cache usage, and queue depth.

:::warning
In NGF with the Gateway API Inference Extension (GAIE), never mix a plain `Service` `backendRef` and an `InferencePool` `backendRef` on the **same path** using header matches—keep any plain-`Service` A/B baseline on its own path prefix (e.g., `/rr` with `URLRewrite`) so NGF generates a valid NGINX configuration.
:::

## Mission Goals

1. **Enable Real-Time SSE Streaming:** Eliminate token buffering stalls and premature 60-second timeouts on `/api/v1/stream` using NGF proxy/timeout policies so time-to-first-token (TTFT) arrives in `< 2s` and long streams complete past 65s.
2. **Enable Inference-Aware Routing (`InferencePool` + EPP):** Switch `/v1/completions` from the plain `Service` to the GAIE `InferencePool` (`vllm-qwen3-32b`) backed by the Endpoint Picker (`EPP`), proving shared-prefix prompts stick to one cached pod and overloaded hot pods are avoided (keeping `/rr` on a separate path if comparing baseline vs. `InferencePool`).
3. **Tune Upstream Keepalives for Concurrency:** Apply NGF `UpstreamSettingsPolicy` keepalive tuning so concurrent RAG inference requests reuse upstream connections cleanly with zero resets.

## Action

Inspect existing NGF `HTTPRoute`, `InferencePool`, `ProxySettingsPolicy`, and `UpstreamSettingsPolicy` objects in `{{ rag_namespace }}`, as well as the `endpoint-picker-shim` container in `{{ ngf_namespace }}`. Disable response buffering and extend read timeouts on `/api/v1/stream`, target `InferencePool/vllm-qwen3-32b` on `/v1/completions`, tune upstream keepalives, and validate SSE streaming, shared-prefix affinity (`X-Inference-Pod`), hot-pod avoidance, and concurrency through `https://{{ bigip_vip }}`.

---

## Outcome Verification & Checks

:::test checklist
question: "Goal 1 — Which two NGINX / NGF proxy behaviors must be adjusted on `/api/v1/stream` so LLM SSE tokens stream immediately and survive 65+ second generations? (Select 2)"
points: 10
options:
  - "Disable upstream response buffering (`proxy_buffering off` / NGF streaming proxy setting) so tokens flush immediately"
  - "Extend the upstream read timeout past the default 60s window"
  - "Enable aggressive gzip response buffering for 1 MB chunks"
  - "Reduce keepalive timeout to 1 second"
correct: [0, 1]
hints:
  - text: "Think about why tokens appear all at once (buffering) and why long reasoning outputs terminate at exactly 60 seconds (timeout)."
    penalty: 2
  - text: "Check NGF `ProxySettingsPolicy` (or `SnippetsFilter` / `UpstreamSettingsPolicy`) for response buffering and `readTimeout` settings attached to the streaming route."
    penalty: 3
explanation: "Disabling response buffering delivers tokens immediately (low TTFT), and extending read timeouts prevents 504 errors on long generations."
:::

:::test free-response
question: "Goal 2 — Which Kubernetes Gateway API Inference Extension `backendRef` kind (paired with NGF's `endpoint-picker-shim` and Endpoint Picker) replaces a plain `Service` so `/v1/completions` routes using prompt prefix cache, queue depth, and KV-cache metrics?"
points: 10
keywords:
  - InferencePool
min_keywords: 1
hints:
  - text: "Check the GAIE `inference.networking.k8s.io/v1` resource kind referenced in `HTTPRoute.spec.rules[].backendRefs[]`."
    penalty: 2
  - text: "Target `kind: InferencePool` (`group: inference.networking.k8s.io`, `name: vllm-qwen3-32b`) instead of a plain `Service`."
    penalty: 3
explanation: "Pointing an `HTTPRoute` at an `InferencePool` lets NGF query the Endpoint Picker (EPP) over gRPC (`endpoint-picker-shim`) to stick shared prompt prefixes and route around overloaded pods."
:::

:::test multiple-choice
question: "Goal 3 — Which NGF policy CRD tunes persistent upstream connection pooling (`keepalive`) between NGINX data-plane pods and backend LLM services?"
points: 10
options:
  - "ClientSettingsPolicy"
  - "UpstreamSettingsPolicy"
  - "RateLimitPolicy"
  - "ReferenceGrant"
answer: 1
hints:
  - text: "Differentiate NGF policies that control client-to-NGF settings from policies that control NGF-to-backend Service settings."
    penalty: 2
  - text: "Look at `UpstreamSettingsPolicy` targeting the LLM backend `Service` to configure keepalive connection reuse."
    penalty: 3
explanation: "`UpstreamSettingsPolicy` configures upstream connection reuse (`keepalive`), reducing handshake overhead and improving TTFT under concurrent load."
:::

:::validation
title: "Check Your Work — AI Streaming & Inference-Aware Routing"
checks:
  - label: "SSE stream at /api/v1/stream delivers TTFT < 2s and completes past 65s without 504"
    type: probe
    resource: /verify/t09/sse-stream-unbuffered
    expected: "200"
  - label: "Shared-prefix prompts stick to one X-Inference-Pod and overloaded hot pod receives 0 requests via InferencePool"
    type: probe
    resource: /verify/t09/inferencepool-prefix-hotpod
    expected: "200"
  - label: "InferencePool, ProxySettingsPolicy, and UpstreamSettingsPolicy report Accepted=True under concurrency"
    type: probe
    resource: /verify/t09/ngf-ai-policies-accepted
    expected: "200"
:::
