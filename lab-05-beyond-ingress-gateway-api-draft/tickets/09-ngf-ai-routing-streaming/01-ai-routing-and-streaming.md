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
  text: "Also, requests with `X-Model-Tier: pro` are still hitting `llm-fast` instead of `llm-pro`, and concurrent bursts are taking extra handshake overhead."
:::

## Situation

Your RAG application exposes `/api/v1/stream` for real-time Server-Sent Events (SSE) token delivery and `/api/v1/chat` for tiered LLM inference (`llm-fast` for standard Q&A, `llm-pro` for deep reasoning). Default reverse-proxy settings buffer upstream chunks and enforce a 60-second read timeout, breaking long LLM responses, while routing and upstream pooling aren't tuned for AI inference workloads.

## Mission Goals

1. **Enable Real-Time SSE Streaming:** Eliminate token buffering stalls and premature 60-second timeouts on `/api/v1/stream` using NGF proxy/timeout policies so time-to-first-token (TTFT) arrives in `< 2s` and long streams complete past 65s.
2. **Route by AI Model Tier:** Configure `/api/v1/chat` `HTTPRoute` rules (or NGF `InferencePool` routing) so requests with `X-Model-Tier: pro` route to `llm-pro` while default queries fall back to `llm-fast`.
3. **Tune Upstream Keepalives for Concurrency:** Apply NGF `UpstreamSettingsPolicy` keepalive tuning so concurrent RAG inference requests reuse upstream connections cleanly with zero resets.

## Action

Inspect existing NGF `HTTPRoute`, `ProxySettingsPolicy`, and `UpstreamSettingsPolicy` objects in `{{ rag_namespace }}`. Disable response buffering and extend read timeouts on the streaming route, configure model-tier routing between `llm-pro` and `llm-fast`, tune upstream keepalives, and validate SSE streaming + concurrency through `https://{{ bigip_vip }}`.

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
question: "Goal 2 — In your `/api/v1/chat` `HTTPRoute` (or NGF Inference routing), which request header and value routes complex reasoning queries to `llm-pro` instead of `llm-fast`?"
points: 10
keywords:
  - X-Model-Tier
  - pro
min_keywords: 2
hints:
  - text: "Inspect the `matches[].headers` rule needed on `/api/v1/chat` to distinguish reasoning requests from standard Q&A."
    penalty: 2
  - text: "Match exact header `X-Model-Tier: pro` to `llm-pro`, leaving the unmatched `/api/v1/chat` rule to target `llm-fast`."
    penalty: 3
explanation: "Matching `X-Model-Tier: pro` in `HTTPRoute` cleanly directs reasoning workloads to `llm-pro` while defaulting standard traffic to `llm-fast`."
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
title: "Check Your Work — AI Streaming & Model Routing"
checks:
  - label: "SSE stream at /api/v1/stream delivers TTFT < 2s and completes past 65s without 504"
    resource: sse-stream-unbuffered
    expected: "pass"
  - label: "X-Model-Tier: pro routes to llm-pro and default /api/v1/chat hits llm-fast"
    resource: model-tier-routing
    expected: "llm-pro/llm-fast"
  - label: "ProxySettingsPolicy and UpstreamSettingsPolicy report Accepted=True under 20-request concurrency"
    resource: ngf-ai-policies-accepted
    expected: "True"
:::
