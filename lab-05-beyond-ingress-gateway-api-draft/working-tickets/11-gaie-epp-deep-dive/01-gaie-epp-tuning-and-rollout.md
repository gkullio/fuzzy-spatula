---
title: "Tuning GAIE Endpoint Picker Scorers, Telemetry, and Canary InferencePools"
type: ticket
points: 30
---

**Persona:** AI Engineer

:::chat
channel: "#ai-inference-ops"
---
- from: "AI Platform Lead"
  time: "15:10"
  text: "Earlier someone stripped `metrics-data-source` from `EndpointPickerConfig` during tuning and the EPP stopped avoiding the hot pod. Can you restore balanced scorer weights and expose `/metrics` on port `9090` so we can verify prefix-cache hit ratios?"
- from: "ML Release"
  time: "15:12"
  text: "Once telemetry is green, we also need an 80/20 canary rollout from `vllm-qwen3-32b` to `vllm-qwen3-32b-v2` using weighted `InferencePool` backends."
:::

## Situation

The Gateway API Inference Extension (`GAIE`) Endpoint Picker (`EPP`) makes routing decisions at startup based on its `EndpointPickerConfig` plugin chain and weights, and exposes Prometheus metrics on `:9090/metrics` gated by Kubernetes `TokenReview` / `SubjectAccessReview`. Meanwhile, rolling out a new model revision (`vllm-qwen3-32b-v2`) requires splitting `HTTPRoute` weights across two `InferencePool`s so each pool runs its own dedicated EPP.

## Mission Goals

1. **Tune EPP Scorer Plugins Safely:** Restore a balanced `EndpointPickerConfig` (`queue-scorer: 2`, `kv-cache-utilization-scorer: 2`, `prefix-cache-scorer: 3`) with `metrics-data-source` and `core-metrics-extractor` intact, restart the EPP Deployment so new weights take effect, and confirm both prefix stickiness and hot-pod avoidance.
2. **Observe Authenticated EPP Prometheus Metrics:** Configure `system:auth-delegator` RBAC and a `metrics-reader` ServiceAccount token to query `:9090/metrics`, verifying `inference_pool_per_pod_queue_size` and `inference_extension_prefix_indexer_hit_ratio_*`.
3. **Execute an 80/20 `InferencePool` Canary Rollout:** Deploy `vllm-qwen3-32b-v2` with its own `InferencePool`/EPP and configure `HTTPRoute` `backendRefs` weights (`80` / `20`) through `https://{{ bigip_vip }}`.

## Action

Inspect the EPP Helm values / `EndpointPickerConfig` in `{{ rag_namespace }}`, restore the required metrics plugins and balanced scorer weights, and restart the EPP pod. Apply the Prometheus metrics RBAC (`system:auth-delegator` + `metrics-reader`), query `:9090/metrics`, then deploy the `v2` `InferencePool` and update the `HTTPRoute` to split traffic 80/20 without altering `rag-gateway` or BIG-IP CIS.

---

## Outcome Verification & Checks

:::test checklist
question: "Goal 1 — Which two plugins MUST remain in `EndpointPickerConfig` so `queue-scorer` and `kv-cache-utilization-scorer` receive live `/metrics` data from vLLM pods, and what action applies changes after `helm upgrade`? (Select 2)"
points: 10
options:
  - "Keep `metrics-data-source` and `core-metrics-extractor` in the plugin list and restart the EPP Deployment (`kubectl rollout restart`)"
  - "Remember that balanced weights (`queue: 2`, `kv-cache: 2`, `prefix-cache: 3`) let load signals (`2 + 2 = 4`) override prefix affinity (`3`) when a pod saturates"
  - "Remove `core-metrics-extractor` to double prefix-cache hit ratios"
  - "Restart BIG-IP VE instead of the EPP Deployment"
correct: [0, 1]
hints:
  - text: "Think about which plugins scrape `/metrics` from model pods and when the EPP reads its plugin configuration."
    penalty: 2
  - text: "EPP only reads `EndpointPickerConfig` at startup (requiring a rollout restart), and without `metrics-data-source` + `core-metrics-extractor` the load scorers have no data."
    penalty: 3
explanation: "`metrics-data-source` and `core-metrics-extractor` feed queue and KV-cache metrics into the scorers, and restarting the EPP applies updated weights (`2/2/3`) so load overrides prefix affinity on hot pods."
:::

:::test free-response
question: "Goal 2 — Which Kubernetes ClusterRole must be bound to the EPP ServiceAccount (`vllm-qwen3-32b-epp`) so it can validate bearer tokens (`TokenReview` / `SubjectAccessReview`) on `:9090/metrics` without returning HTTP `500`?"
points: 10
keywords:
  - system:auth-delegator
min_keywords: 1
hints:
  - text: "Inspect the ClusterRoleBinding required whenever a Kubernetes workload delegates bearer-token authentication to the API server."
    penalty: 2
  - text: "Bind `ClusterRole/system:auth-delegator` to the `vllm-qwen3-32b-epp` ServiceAccount in `{{ rag_namespace }}`."
    penalty: 3
explanation: "Without `system:auth-delegator`, the EPP cannot validate `metrics-reader` ServiceAccount tokens via `TokenReview`/`SubjectAccessReview` and returns `500` on `/metrics`."
:::

:::test multiple-choice
question: "Goal 3 — When an `HTTPRoute` splits traffic `80/20` between `InferencePool/vllm-qwen3-32b` and `InferencePool/vllm-qwen3-32b-v2`, how are individual model pods selected?"
points: 10
options:
  - "BIG-IP CIS selects the pod directly via AS3 round-robin"
  - "NGF first selects the target `InferencePool` by `HTTPRoute` weight (80/20), and that pool's own Endpoint Picker scores and selects the best pod inside it"
  - "One shared Endpoint Picker manages pods across all namespaces without labels"
  - "NGF ignores `weight` whenever `kind: InferencePool` is used"
answer: 1
hints:
  - text: "Separate gateway-level traffic splitting (`HTTPRoute` `backendRefs[].weight`) from pool-level pod scoring (each `InferencePool`'s EPP)."
    penalty: 2
  - text: "Each `InferencePool` has its own Endpoint Picker; NGF applies the `80/20` pool weight first and then delegates pod selection to the chosen pool's EPP."
    penalty: 3
explanation: "Combining Gateway API `weight` with `InferencePool` preserves portable 80/20 rollout splits at NGF while keeping prefix/load-aware EPP scheduling inside each model pool."
:::

:::validation
title: "Check Your Work — EPP Tuning, Metrics & Canary InferencePool"
checks:
  - label: "EPP restarts with balanced 2/2/3 scorer weights and avoids hot pod while keeping shared prefixes sticky"
    resource: epp-scorers-balanced
    expected: "pass"
  - label: "Bearer-token scrape of EPP :9090/metrics returns 200 with inference_pool_* and prefix_indexer metrics"
    resource: epp-metrics-200
    expected: "200"
  - label: "50-request split distributes ~80% to vllm-qwen3-32b and ~20% to vllm-qwen3-32b-v2"
    resource: canary-inferencepool-80-20
    expected: "pass"
:::
