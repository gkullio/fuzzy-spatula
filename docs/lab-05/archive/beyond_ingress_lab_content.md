# Lab Title: Beyond Ingress: Kubernetes Traffic with Gateway API, BIG-IP CIS, and NGINX Gateway Fabric

**Lab Owner:** Micheal Kingston, Gage Kulland, Jasen Stoeker, Gregg Marxer  
**Topic:** Kubernetes Gateway API, BIG-IP Container Ingress Services (CIS), NGINX Gateway Fabric (NGF), NGINX  
**Duration:** Pre-Lab 30 min · Execution 90 min  
**Total Scenarios:** 10

<!-- Hints must not include screenshots of product or platform interfaces. -->

---

## Scenario 1: Untangling Ingress Sprawl at the BIG-IP CIS Edge

### Scenario
- **Persona:** Network Engineer
- **Situation:** Your organization is preparing to launch a new AI-powered RAG application (`rag-web` and `rag-api`) in Kubernetes, but legacy `Ingress` sprawl has left overlapping host/path rules across namespaces. External clients hitting the BIG-IP Virtual IP intermittently receive `503 Service Unavailable` errors because BIG-IP Container Ingress Services (CIS) is monitoring stale endpoints and mismatched health checks.
- **Goal:** Restore deterministic, healthy north-south ingress from BIG-IP into the cluster through BIG-IP CIS without relying on fragile multi-team `Ingress` annotation overrides.
- **Action:** Audit the CIS deployment arguments, BIG-IP virtual server/pool health state, and Kubernetes service/CRD bindings in the edge namespace. Correct the CIS-managed resource configuration and health monitor alignment so BIG-IP routes external HTTPS traffic cleanly to active in-cluster NGINX ingress pods.
- **Result:** External BIG-IP VIP traffic reaches the cluster reliably with green pool health and zero `503` responses.

### Hints
- **Hint 1:** Compare what BIG-IP CIS thinks the backend pool members and readiness path are against the actual Service ports and health endpoint exposed by the in-cluster NGINX tier.
- **Hint 2:** Inspect the CIS controller logs (`kubectl logs` in the CIS namespace) and the `VirtualServer` / `TLSProfile` / health monitor spec to verify the target `servicePort`, `healthMonitors` path, and `poolMemberType` match the cluster CNI/NodePort topology.

### Verification
- **Method:** script / curl
- **Steps:**
  1. Run 20 sequential HTTPS requests against `https://<bigip-vip>/rag/health` using `curl -sk -o /dev/null -w "%{http_code}\n"`.
  2. Query the CIS-managed `VirtualServer` status and BIG-IP pool member availability via the lab validation script.
- **Expected Outcome:** All 20 requests return HTTP `200`, and the CIS `VirtualServer` reports `Status: Ok` with all expected pool members marked active/available.
- **Required Integrations:** Lab validation runner with access to the Kubernetes API (`kubeconfig`) and network reachability to the BIG-IP VIP.

### Scoring
| Hints Used | Points |
|---|---|
| None | 10 |
| Hint 1 | 8 |
| Hint 2 | 5 |

---

## Scenario 2: Separating Platform Ownership from App Routing with Gateway API & NGF

### Scenario
- **Persona:** DevOps Engineer
- **Situation:** Two application teams share the legacy NGINX Ingress Controller. Last week, a developer pushed a misconfigured `Ingress` snippet that broke timeouts for the entire cluster. Platform leadership has mandated migrating to Kubernetes Gateway API with NGINX Gateway Fabric (NGF) so platform teams control listeners and security boundaries while app teams independently manage routes.
- **Goal:** Deploy a role-separated NGF `Gateway` that accepts `HTTPRoute` attachments only from approved application namespaces while isolating unauthorized namespaces.
- **Action:** Inspect the installed NGF `GatewayClass` and existing namespace labels. Define an NGF-backed `Gateway` with TLS listener configuration and strict `allowedRoutes` namespace/selector boundaries, then migrate the `rag-web` routing from legacy `Ingress` to a dedicated `HTTPRoute`.
- **Result:** The NGF `Gateway` is programmed, `rag-web` is served through Gateway API, and unauthorized namespaces cannot attach routes to the shared listener.

### Hints
- **Hint 1:** Think about how Gateway API splits `Gateway` (owned by infrastructure/platform) from `HTTPRoute` (owned by app teams)—specifically which field on a `Gateway` listener governs cross-namespace attachment.
- **Hint 2:** Check `spec.listeners[].allowedRoutes.namespaces` (`from: Selector` with a matching namespace label) on the `Gateway`, and confirm the `HTTPRoute` references the `Gateway` via `parentRefs` and reports `Accepted=True` and `ResolvedRefs=True`.

### Verification
- **Method:** script / kubectl
- **Steps:**
  1. Check `Gateway` status conditions (`Programmed=True`, `Accepted=True`) for the NGF `Gateway`.
  2. Apply/inspect a test `HTTPRoute` in an unapproved namespace targeting the `Gateway` and verify its attachment status.
  3. Send an HTTPS request through the NGF `Gateway` endpoint for `rag-web`.
- **Expected Outcome:** The authorized `rag-web` `HTTPRoute` resolves with HTTP `200`, while the unauthorized namespace `HTTPRoute` is rejected with `Accepted=False` (`NotAllowedByListeners`).
- **Required Integrations:** Lab validation runner with `kubectl` read access to Gateway API CRDs and HTTP reachability to the NGF data-plane service.

### Scoring
| Hints Used | Points |
|---|---|
| None | 10 |
| Hint 1 | 8 |
| Hint 2 | 5 |

---

## Scenario 3: Bridging BIG-IP CIS and NGINX Gateway Fabric with GatewayLink

### Scenario
- **Persona:** Network Engineer
- **Situation:** Your NGF `Gateway` works inside the cluster, but external users arriving at the BIG-IP VIP still hit the legacy Ingress Controller—and pointing BIG-IP directly at individual application pods would reintroduce massive BIG-IP control-plane churn as pods scale. You need BIG-IP CIS to discover and front the NGF data plane dynamically while preserving real client IP visibility.
- **Goal:** Connect BIG-IP CIS to NGINX Gateway Fabric using GatewayLink so BIG-IP routes external traffic stably to the NGF data-plane pods across the edge-to-cluster boundary with client IP preservation.
- **Action:** Examine the NGF `NginxProxy` settings and CIS integration manifests. Configure NGF's `ExternalLoadBalancer` resource (GatewayLink) and `NginxProxy` readiness/client-IP handling so CIS automatically provisions the BIG-IP virtual server targeting NGF's data-plane endpoints without losing `Host` or client IP context.
- **Result:** External traffic flows cleanly from BIG-IP (managed by CIS) into NGINX Gateway Fabric, and backend RAG services log the true client IP and original `Host` header.

### Hints
- **Hint 1:** Instead of manually maintaining BIG-IP pool members for every application pod, look for the NGF custom resource designed for external load balancer integration with CIS, and verify how NGF exposes health and client IP metadata to an upstream proxy.
- **Hint 2:** Inspect `ExternalLoadBalancer` and `NginxProxy` (checking `rewriteClientIP` / `PROXY` protocol or `X-Forwarded-For` trusted proxies, plus `/nginx-ready` health probing) alongside CIS status to ensure the BIG-IP pool tracks NGF data-plane pods cleanly.

### Verification
- **Method:** curl / script
- **Steps:**
  1. Send a request to `https://<bigip-vip>/rag/whoami` with custom `Host` and simulated upstream client headers.
  2. Query the `ExternalLoadBalancer` resource status and CIS-managed BIG-IP pool member list.
- **Expected Outcome:** HTTP `200` is returned from the RAG backend via NGF, the echoed response confirms the expected `Host` and client IP propagation, and the BIG-IP pool targets the NGF data-plane endpoints rather than individual app pods.
- **Required Integrations:** Lab validation runner with `kubectl` access to NGF/CIS CRDs and network access to the BIG-IP VIP.

### Scoring
| Hints Used | Points |
|---|---|
| None | 10 |
| Hint 1 | 8 |
| Hint 2 | 5 |

---

## Scenario 4: Executing a Zero-Downtime Canary Cutover with Gateway API Traffic Splitting

### Scenario
- **Persona:** DevOps Engineer
- **Situation:** The application team has deployed `rag-api-v2` with a faster vector retrieval pipeline alongside `rag-api-v1`. Under legacy Ingress, weighted canary splits required proprietary annotations and risky controller reloads. You need a portable rollout that sends a small percentage of production traffic to `v2` while letting QA test `v2` deterministically.
- **Goal:** Split `/api/v1/query` traffic 90/10 between `rag-api-v1` and `rag-api-v2` at the NGF layer, while routing requests carrying `X-Canary: true` exclusively to `rag-api-v2`.
- **Action:** Modify the `HTTPRoute` rules for the RAG API so header-matched QA requests take precedence over the weighted production split, without making any changes to BIG-IP CIS or the `Gateway` listener.
- **Result:** QA traffic hits `rag-api-v2` 100% of the time, while standard production traffic distributes ~90% to `v1` and ~10% to `v2` with zero dropped connections.

### Hints
- **Hint 1:** Remember how Gateway API evaluates multiple rules in an `HTTPRoute`: more specific matches (such as header matches) must be structured so they don't get shadowed by broader path rules, and backend weights determine distribution within a single rule.
- **Hint 2:** Add two rules in your `HTTPRoute` for `/api/v1/query`: one matching header `X-Canary: true` pointing solely to `rag-api-v2` (`weight: 1`), and a second rule matching the path with `backendRefs` weighted `90` (`rag-api-v1`) and `10` (`rag-api-v2`).

### Verification
- **Method:** script / curl
- **Steps:**
  1. Send 20 requests to `https://<bigip-vip>/api/v1/query` with `-H "X-Canary: true"` and record the `X-App-Version` response header.
  2. Send 100 requests to `https://<bigip-vip>/api/v1/query` without the canary header and tally `v1` vs. `v2` responses.
- **Expected Outcome:** 20/20 canary requests return `v2`; the 100 standard requests show ~85–95% `v1` and ~5–15% `v2`, with zero non-200 responses.
- **Required Integrations:** Lab validation runner with HTTP access to the BIG-IP VIP.

### Scoring
| Hints Used | Points |
|---|---|
| None | 10 |
| Hint 1 | 8 |
| Hint 2 | 5 |

---

## Scenario 5: Enforcing Zero-Trust Ingress Boundaries & End-to-End TLS Across CIS and NGF

### Scenario
- **Persona:** SecOps Engineer
- **Situation:** A pre-launch security review uncovered two critical findings: the internal `/admin/reindex` vector-database endpoint is reachable from the public BIG-IP VIP through the shared `HTTPRoute`, and traffic between BIG-IP and the NGF data plane traverses the cluster network in plaintext HTTP.
- **Goal:** Block external access to `/admin/reindex` while keeping it reachable internally, and enforce encrypted TLS transport between BIG-IP (CIS) and NGF as well as from NGF to sensitive backend services.
- **Action:** Separate public vs. internal route exposure across your `Gateway`/`HTTPRoute` boundaries so `/admin/reindex` is excluded from the public listener, and configure TLS between the BIG-IP CIS upstream profile and NGF's HTTPS listener (plus backend TLS verification where required).
- **Result:** External attempts to reach `/admin/reindex` are denied, public RAG routes remain accessible, and all hops from client → BIG-IP → NGF are encrypted.

### Hints
- **Hint 1:** Separate your blast radius: external listeners managed via GatewayLink should only expose public `HTTPRoute` paths, while administrative routes belong on an internal-only `Gateway` or explicitly denied path rule—and check both BIG-IP server-side TLS and NGF `BackendTLSPolicy` / TLS listeners.
- **Hint 2:** Remove or isolate `/admin/reindex` from the external `HTTPRoute` (or attach an explicit deny/internal-only `Gateway`), enable an HTTPS listener on the NGF `Gateway` with a valid cluster TLS secret, and configure CIS `VirtualServer` / `TLSProfile` (`reencrypt`) so BIG-IP connects to NGF over TLS.

### Verification
- **Method:** curl / script
- **Steps:**
  1. Run `curl -sk -o /dev/null -w "%{http_code}" https://<bigip-vip>/admin/reindex` from the external test client.
  2. Run `curl -sk -o /dev/null -w "%{http_code}" https://<bigip-vip>/rag/` from the external test client.
  3. Inspect the CIS `TLSProfile`/BIG-IP pool port (`443`/`8443`) and NGF `Gateway` HTTPS listener status via the validation script.
- **Expected Outcome:** Step 1 returns `403` or `404`; Step 2 returns `200`; Step 3 confirms BIG-IP-to-NGF traffic uses TLS rather than plaintext port 80.
- **Required Integrations:** Lab validation runner with external HTTP access to the BIG-IP VIP and `kubectl` access to CIS/NGF resources.

### Scoring
| Hints Used | Points |
|---|---|
| None | 10 |
| Hint 1 | 8 |
| Hint 2 | 5 |

---

## Scenario 6: Rapid Post-Mythos CVE Remediation — Upgrading NGINX & NGF with Zero Dropped Requests

### Scenario
- **Persona:** DevSecOps Engineer
- **Situation:** In a post-Mythos threat landscape, AI-assisted vulnerability discovery has drastically compressed patch windows. A critical CVE affecting NGINX HTTP/2 frame handling and request parsing has just been published. Your cluster is running an unpatched version of NGINX Gateway Fabric and its NGINX data-plane containers, and you must remediate before the compliance deadline without interrupting live RAG traffic.
- **Goal:** Identify every unpatched NGINX / NGF component in the cluster, roll out the patched NGF control-plane and NGINX data-plane release seamlessly, and prove zero dropped requests during BIG-IP CIS endpoint transitions.
- **Action:** Audit the currently deployed NGF and NGINX image tags, verify that replica counts, `PodDisruptionBudget`, and BIG-IP CIS health checks allow graceful pod draining, and execute the Helm/manifest upgrade to the patched NGF release while running continuous synthetic traffic against the BIG-IP VIP.
- **Result:** All NGF control-plane and NGINX data-plane pods run the patched image version, zero `5xx` errors occur during the rolling upgrade, and the CVE regression probe is mitigated.

### Hints
- **Hint 1:** Before upgrading, look at why a single-replica NGF deployment or aggressive BIG-IP CIS monitor interval would drop traffic during a rolling update—ensure graceful draining and high availability are active before bumping the version.
- **Hint 2:** Check `kubectl get pods -n nginx-gateway -o jsonpath='{.items[*].spec.containers[*].image}'`, confirm `replicas >= 2` and `terminationGracePeriodSeconds` / preStop draining align with the BIG-IP `/nginx-ready` probe, then perform `helm upgrade` to the lab's patched NGF chart/tag while running the background probe script.

### Verification
- **Method:** script
- **Steps:**
  1. Validation script inspects all running NGF control-plane and NGINX data-plane container images against the patched version target.
  2. Validation script reviews the continuous `curl` log recorded during the upgrade window and fires the simulated malformed HTTP/2 / header CVE check.
- **Expected Outcome:** 100% of NGF/NGINX pods match the patched version, continuous load logs show `0` failed (`5xx`/connection reset) requests, and the CVE probe is safely rejected (`400`/`403` or handled without worker crash).
- **Required Integrations:** Lab validation runner with `kubectl`, Helm access, and continuous HTTP probe capability against the BIG-IP VIP.

### Scoring
| Hints Used | Points |
|---|---|
| None | 10 |
| Hint 1 | 8 |
| Hint 2 | 5 |

---

## Scenario 7: Mitigating Automated Scrapers & Burst Abuse Across BIG-IP CIS and NGF

### Scenario
- **Persona:** SecOps Engineer
- **Situation:** Automated scrapers and unauthenticated scripts are flooding `/api/v1/query` with bursty traffic and known abusive `User-Agent` signatures (`rag-scraper/1.0`), exhausting worker CPU and degrading latency for real users.
- **Goal:** Stop abusive client signatures immediately and enforce per-client request rate limits on `/api/v1/query` without blocking legitimate bursty user sessions.
- **Action:** Design a layered mitigation using BIG-IP CIS policy controls and NGINX Gateway Fabric's native `RateLimitPolicy` (and/or request-matching filter) so known bad signatures are rejected cleanly and high-frequency callers are throttled with `429 Too Many Requests`.
- **Result:** Malicious scraper signatures are blocked (`403`), excessive request bursts are rate-limited (`429`), and normal user queries continue returning `200`.

### Hints
- **Hint 1:** Combine deterministic signature blocking at the edge or route level with stateful rate limiting attached directly to the `/api/v1/query` `HTTPRoute` so other routes like static `/rag` assets aren't accidentally throttled.
- **Hint 2:** Attach an NGF `RateLimitPolicy` targeting the `rag-api` `HTTPRoute` (configuring `requests.rate` and `unit` per client key such as `$binary_remote_addr` or forwarded client IP) and add a rule/policy matching `User-Agent: rag-scraper/1.0` to return `403`.

### Verification
- **Method:** curl / script
- **Steps:**
  1. Send a single compliant request to `https://<bigip-vip>/api/v1/query` with a standard browser `User-Agent`.
  2. Send a request with `-A "rag-scraper/1.0"`.
  3. Send a rapid burst of 30 requests within 2 seconds from a single client identity to `/api/v1/query`.
- **Expected Outcome:** Step 1 returns `200`; Step 2 returns `403`; Step 3 returns `200` for initial requests within the allowed rate and `429` once the threshold is exceeded.
- **Required Integrations:** Lab validation runner with HTTP access to the BIG-IP VIP.

### Scoring
| Hints Used | Points |
|---|---|
| None | 10 |
| Hint 1 | 8 |
| Hint 2 | 5 |

---

## Scenario 8: Enforcing Policy-as-Code Guardrails for Gateway API & CIS Manifests

### Scenario
- **Persona:** DevSecOps Engineer
- **Situation:** An urgent developer pull request nearly deployed a staging `HTTPRoute` with a wildcard hostname (`*`), a cross-namespace `backendRef` without a `ReferenceGrant`, and an unencrypted listener override—threatening to hijack production RAG traffic on the BIG-IP VIP.
- **Goal:** Remediate the broken Gateway API and CIS manifests and ensure the repository's automated validation checks reject unsafe configurations while passing compliant ones.
- **Action:** Inspect the failing manifests in the lab's GitOps directory, identify every Gateway API security and multi-tenancy violation (wildcard hostnames, missing `ReferenceGrant`, unapproved `GatewayClass`), correct the manifests, and run the policy validation suite.
- **Result:** The unsafe reference fixtures fail policy checks as expected, the remediated manifests pass cleanly, and the updated `HTTPRoute` reconciles cleanly in NGF without warning conditions.

### Hints
- **Hint 1:** Look at both Kubernetes Gateway API cross-namespace rules (how an `HTTPRoute` in one namespace is permitted to reference a `Service` in another) and organizational host/TLS conventions before running the linter.
- **Hint 2:** Replace `hostnames: ["*"]` with the explicit FQDN, add a `ReferenceGrant` in the target backend namespace permitting `HTTPRoute` access from the route's namespace, and verify with the repo's policy check script and `kubectl apply --dry-run=server`.

### Verification
- **Method:** script
- **Steps:**
  1. Execute the lab's policy-as-code validation script against the student's remediated manifest directory and the built-in negative test fixtures.
  2. Apply the remediated manifest and inspect `HTTPRoute` `ResolvedRefs` and `Accepted` conditions via `kubectl`.
- **Expected Outcome:** Negative fixtures fail validation; the student's remediated manifests pass 100% of policy checks and report `Accepted=True` and `ResolvedRefs=True` in-cluster.
- **Required Integrations:** Lab validation runner with access to the GitOps workspace directory and `kubectl`.

### Scoring
| Hints Used | Points |
|---|---|
| None | 10 |
| Hint 1 | 8 |
| Hint 2 | 5 |

---

## Scenario 9: AI-Aware Traffic Routing & Streaming Optimization with NGINX Gateway Fabric

### Scenario
- **Persona:** AI Engineer
- **Situation:** Your RAG application serves two distinct inference backends: a low-latency model (`llm-fast`) for standard Q&A and a heavy reasoning model (`llm-pro`) for complex analysis, plus Server-Sent Events (SSE) token streaming on `/api/v1/stream`. Currently, SSE streams stall or time out mid-generation due to default proxy buffering/timeouts, and all queries hit `llm-fast` regardless of model intent or backend GPU queue pressure.
- **Goal:** Configure NGF to stream SSE inference responses smoothly without buffering stalls and route requests intelligently between `llm-fast` and `llm-pro` (using Gateway API routing and NGF's AI/Inference routing controls).
- **Action:** Diagnose why SSE tokens arrive in chunks or disconnect at 60 seconds, tune NGF proxy/upstream timeout and buffering policies for streaming routes, and configure `HTTPRoute` / `InferencePool` (or attribute-based AI routing) so `X-Model-Tier: pro` and reasoning queries reach `llm-pro` while standard queries reach `llm-fast`.
- **Result:** SSE tokens stream incrementally from first byte to completion without premature timeouts, and AI requests route accurately to the intended model pool.

### Hints
- **Hint 1:** Think about what NGINX does by default to upstream responses (buffering and idle read timeouts) that breaks real-time LLM token streaming, and how NGF attaches proxy behavior and AI-aware routing policies to an `HTTPRoute`.
- **Hint 2:** Configure an NGF `ProxySettingsPolicy` (or `SnippetsFilter` / `UpstreamSettingsPolicy`) disabling `proxy_buffering` and extending `readTimeout` on the streaming route, and bind the `/api/v1/chat` `HTTPRoute` to match `X-Model-Tier: pro` → `llm-pro` (or the NGF `InferencePool` target) with default fallback to `llm-fast`.

### Verification
- **Method:** curl / script
- **Steps:**
  1. Open an SSE stream to `https://<bigip-vip>/api/v1/stream` and measure time-to-first-token (TTFT) and total stream completion.
  2. Send inference requests with `-H "X-Model-Tier: pro"` and without the header to `https://<bigip-vip>/api/v1/chat` and inspect the responding model identifier.
- **Expected Outcome:** TTFT arrives within <2 seconds (proving unbuffered streaming) and completes past the default timeout window; `X-Model-Tier: pro` returns responses from `llm-pro` while default requests hit `llm-fast`.
- **Required Integrations:** Lab validation runner with HTTP/SSE client capability against the BIG-IP VIP.

### Scoring
| Hints Used | Points |
|---|---|
| None | 10 |
| Hint 1 | 8 |
| Hint 2 | 5 |

---

## Scenario 10: Hardening AI Inference Endpoints Against Oversized Prompts & Token Exhaustion

### Scenario
- **Persona:** AI Engineer
- **Situation:** Stress testing reveals that users (and automated scripts) are submitting multi-megabyte context payloads and rapid-fire concurrent requests to `/api/v1/chat`, causing GPU worker OOMs on `llm-pro`. Meanwhile, callers can probe internal model-telemetry and LoRA adapter management paths (`/v1/models/internal`) exposed on the same backend service.
- **Goal:** Protect the AI inference tier at the NGINX Gateway Fabric layer by enforcing strict payload-size bounds, tighter inference rate limits on expensive model routes, and explicit route-level blocking of internal model-management paths.
- **Action:** Apply NGF `ClientSettingsPolicy`, `RateLimitPolicy`, and strict `HTTPRoute` path/method controls across the AI inference routes so oversized prompts are rejected before touching GPU pods, high-cost `llm-pro` calls are strictly throttled, and internal model-management paths are unreachable externally.
- **Result:** Normal RAG prompts succeed reliably, oversized payloads fail fast at NGF (`413`), bursty `llm-pro` abuse is throttled (`429`), and internal model endpoints are blocked (`403`/`404`).

### Hints
- **Hint 1:** Remember that different NGF policies govern different parts of the request lifecycle: client connection/body limits belong in client-facing NGF policy, burst protection belongs in rate-limiting policy, and path exposure is governed by your `HTTPRoute` rules.
- **Hint 2:** Attach an NGF `ClientSettingsPolicy` with a bounded `body.maxSize` (e.g., `64k` or `128k` for chat prompts), attach a dedicated `RateLimitPolicy` to the `llm-pro` route, and ensure `/v1/models/internal` is omitted from the external `HTTPRoute` (or explicitly returns `403` via route filter/policy).

### Verification
- **Method:** curl / script
- **Steps:**
  1. Submit a valid 2 KB JSON prompt to `https://<bigip-vip>/api/v1/chat`.
  2. Submit a 2 MB JSON payload to `https://<bigip-vip>/api/v1/chat`.
  3. Send a burst of 15 concurrent requests with `-H "X-Model-Tier: pro"`.
  4. Request `https://<bigip-vip>/v1/models/internal`.
- **Expected Outcome:** Step 1 returns `200`; Step 2 returns `413 Payload Too Large` (handled at NGF before reaching the LLM pod); Step 3 triggers `429 Too Many Requests`; Step 4 returns `403` or `404`.
- **Required Integrations:** Lab validation runner with HTTP access to the BIG-IP VIP and pod log/metric inspection to confirm oversized payloads never hit the backend pod.

### Scoring
| Hints Used | Points |
|---|---|
| None | 10 |
| Hint 1 | 8 |
| Hint 2 | 5 |
