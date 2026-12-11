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
- **Situation:** Your organization is preparing to launch a new AI-powered RAG application (`rag-web` and `rag-api`) in Kubernetes, but legacy `Ingress` sprawl across namespaces has left overlapping host and path definitions. External clients hitting the BIG-IP Virtual IP intermittently receive `503 Service Unavailable` errors, plain HTTP requests fail to redirect to HTTPS, and BIG-IP Container Ingress Services (CIS) is probing stale endpoints with a mismatched health monitor.
- **Goals:**
  1. Resolve the conflicting legacy `Ingress` host/path overlaps across namespaces so north-south ownership is deterministic.
  2. Align the CIS-managed `VirtualServer` configuration (`servicePort`, health monitor path, and `poolMemberType`) with active in-cluster NGINX ingress pods so pool health turns green with zero `503` responses.
  3. Enforce HTTPS termination (`TLSProfile`) with automatic HTTP-to-HTTPS redirection at the BIG-IP CIS edge without disrupting `/rag/health`.
- **Action:** Audit the CIS deployment arguments, BIG-IP virtual server/pool health state, TLS profile bindings, and Kubernetes `Ingress`/CRD resources across the affected namespaces. Remove conflicting routing rules, correct the CIS `VirtualServer` and health monitor configuration, and enable clean HTTPS termination with HTTP redirect so external traffic reaches the in-cluster NGINX tier reliably.
- **Result:** Conflicting routes are eliminated, BIG-IP enforces HTTPS with redirect, and VIP traffic reaches the cluster with green pool health and zero `503` responses.

### Hints
- **Hint 1:** Look at three separate failure points between BIG-IP and the cluster: duplicate host/path ownership across namespaces, a mismatch between what CIS monitors and what NGINX exposes, and missing HTTP-to-HTTPS redirect/TLS binding on the CIS resource.
- **Hint 2:** Inspect CIS controller logs (`kubectl logs` in the CIS namespace), compare `VirtualServer` `servicePort`, `healthMonitors`, and `TLSProfile` (`httpTraffic: redirect`) against the NGINX Service, and prune the duplicate legacy `Ingress` rule.

### Verification
- **Method:** script / curl
- **Steps:**
  1. Run 20 sequential HTTPS requests against `https://<bigip-vip>/rag/health` using `curl -sk -o /dev/null -w "%{http_code}\n"`.
  2. Send an HTTP request to `http://<bigip-vip>/rag/health` and inspect the redirect location and status code.
  3. Query the CIS-managed `VirtualServer` status, BIG-IP pool member availability, and legacy `Ingress` conflict check via the lab validation script.
- **Expected Outcome:** All 20 HTTPS requests return HTTP `200`, HTTP requests return `301`/`308` redirecting to `https://`, no duplicate host/path `Ingress` conflicts remain, and the CIS `VirtualServer` reports `Status: Ok` with all pool members active.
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
- **Situation:** Two application teams share the legacy NGINX Ingress Controller. Last week, a developer pushed a misconfigured `Ingress` snippet that broke timeouts for the entire cluster, and another team accidentally claimed a shared hostname in an unauthorized namespace. Platform leadership has mandated migrating to Kubernetes Gateway API with NGINX Gateway Fabric (NGF) so platform operators own listeners and attachment policies while app teams manage their own routes.
- **Goals:**
  1. Deploy a role-separated NGF `Gateway` with TLS listener configuration and strict `allowedRoutes` namespace-selector boundaries.
  2. Migrate `rag-web` traffic from its legacy `Ingress` resource to a dedicated `HTTPRoute` (preserving path-prefix routing) and retire the legacy `Ingress` rule cleanly.
  3. Validate multi-tenant governance by confirming an unauthorized namespace `HTTPRoute` is rejected by the `Gateway` listener while `rag-web` serves healthy traffic.
- **Action:** Inspect the installed NGF `GatewayClass` and namespace labels. Create an NGF-backed `Gateway` restricting route attachment to approved app namespaces, translate the `rag-web` `Ingress` behavior into an `HTTPRoute` referencing the `Gateway`, remove the retired `Ingress`, and test attachment behavior from both an approved and an unapproved namespace.
- **Result:** The NGF `Gateway` is programmed, `rag-web` is served exclusively via Gateway API, and unauthorized namespaces are blocked from attaching routes to the shared listener.

### Hints
- **Hint 1:** Think about how Gateway API splits `Gateway` (owned by infrastructure/platform) from `HTTPRoute` (owned by app teams)—specifically which listener field governs cross-namespace attachment, and how to ensure legacy `Ingress` rules don't leave stale routes behind.
- **Hint 2:** Configure `spec.listeners[].allowedRoutes.namespaces` (`from: Selector` matching the approved namespace label) on the `Gateway`, create the `rag-web` `HTTPRoute` with `parentRefs` and `PathPrefix`, delete/retire the old `Ingress`, and check `Accepted` / `ResolvedRefs` conditions on both the authorized and unauthorized `HTTPRoute` objects.

### Verification
- **Method:** script / kubectl
- **Steps:**
  1. Check `Gateway` status conditions (`Programmed=True`, `Accepted=True`) for the NGF `Gateway` and confirm the legacy `rag-web` `Ingress` is retired.
  2. Inspect the test `HTTPRoute` in the unapproved namespace targeting the `Gateway` and verify its listener rejection status.
  3. Send an HTTPS request through the NGF `Gateway` endpoint for `rag-web`.
- **Expected Outcome:** The authorized `rag-web` `HTTPRoute` reports `Accepted=True`/`ResolvedRefs=True` and resolves with HTTP `200`, the legacy `Ingress` is removed, and the unauthorized namespace `HTTPRoute` is rejected with `Accepted=False` (`NotAllowedByListeners`).
- **Required Integrations:** Lab validation runner with `kubectl` read access to Gateway API/Ingress objects and HTTP reachability to the NGF data-plane service.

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
- **Situation:** Your NGF `Gateway` works inside the cluster, but external users arriving at the BIG-IP VIP still hit the legacy Ingress Controller. Pointing BIG-IP directly at ephemeral application pods would cause massive BIG-IP control-plane churn as pods scale, yet passing traffic through an intermediate hop currently masks true client IP addresses and fails readiness alignment between BIG-IP and NGF.
- **Goals:**
  1. Connect BIG-IP CIS to NGINX Gateway Fabric via GatewayLink (`ExternalLoadBalancer`) so BIG-IP dynamically targets stable NGF data-plane pods rather than ephemeral application pods.
  2. Align `NginxProxy` readiness probing (`/nginx-ready`) and client-IP preservation (`PROXY` protocol or trusted `X-Forwarded-For` / `rewriteClientIP`) with BIG-IP CIS health monitors.
  3. Validate end-to-end `Host` header and real client-IP propagation from BIG-IP (CIS) → NGF → `rag-web`/`whoami`.
- **Action:** Examine the NGF `NginxProxy` settings, NGF data-plane Service, and CIS integration manifests. Configure NGF's `ExternalLoadBalancer` resource (GatewayLink) targeting the `Gateway`, tune `NginxProxy` client-IP rewriting and readiness probe exposure, and verify that CIS provisions the BIG-IP virtual server and pools pointing strictly to NGF data-plane endpoints.
- **Result:** External traffic flows from BIG-IP (managed by CIS) into NGF data-plane pods with green health checks, and backend RAG services observe the original `Host` header and true client IP.

### Hints
- **Hint 1:** Look for the NGF custom resource built specifically to bridge CIS and NGF without tracking app pods, then check how NGF validates upstream proxy headers/PROXY protocol and reports readiness to BIG-IP.
- **Hint 2:** Configure the `ExternalLoadBalancer` CRD referencing your NGF `Gateway`, inspect `NginxProxy` (`rewriteClientIP` / `trustedAddresses` and `/nginx-ready` probe alignment), and verify the CIS-managed BIG-IP pool members match the NGF data-plane pod/node endpoints.

### Verification
- **Method:** curl / script
- **Steps:**
  1. Send a request to `https://<bigip-vip>/rag/whoami` with an explicit `Host` header and simulated client IP context.
  2. Query the `ExternalLoadBalancer` resource status and CIS-managed BIG-IP pool member list.
  3. Verify the NGF `/nginx-ready` health monitor state on the BIG-IP pool.
- **Expected Outcome:** HTTP `200` is returned from `/rag/whoami`, the echoed response confirms the expected `Host` and preserved client IP, and the BIG-IP pool shows green health targeting NGF data-plane endpoints rather than application pods.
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
- **Situation:** The application team has deployed `rag-api-v2` with an upgraded vector retrieval pipeline alongside `rag-api-v1`. Under legacy Ingress, canary splits required brittle proprietary annotations and risked dropping active connections during controller reloads. You need a portable rollout that lets QA deterministically validate `v2`, shifts a controlled share of production traffic to `v2`, and provides clear version telemetry without touching BIG-IP CIS.
- **Goals:**
  1. Configure precedence-safe `HTTPRoute` rules so QA requests carrying `X-Canary: true` route 100% deterministically to `rag-api-v2`.
  2. Implement a portable 90/10 weighted `backendRefs` split between `rag-api-v1` and `rag-api-v2` for standard `/api/v1/query` traffic at the NGF layer without modifying BIG-IP CIS or the `Gateway` listener.
  3. Add Gateway API response header observability (e.g., `ResponseHeaderModifier` or version headers) and confirm zero failed requests during cutover.
- **Action:** Update the `rag-api` `HTTPRoute` to combine a header-matched QA rule with a weighted production split rule, apply non-intrusive response header tagging to distinguish served traffic cleanly, and verify live traffic distribution through the BIG-IP VIP.
- **Result:** QA traffic hits `rag-api-v2` 100% of the time, standard traffic distributes ~90% to `v1` and ~10% to `v2`, response headers confirm routing decisions, and zero connections drop.

### Hints
- **Hint 1:** Remember how Gateway API prioritizes multiple rules in an `HTTPRoute` (header-matched rules vs. general path rules), how `weight` distributes traffic across `backendRefs`, and which built-in `HTTPRoute` filter modifies response headers.
- **Hint 2:** Define Rule 1 matching `/api/v1/query` + header `X-Canary: true` targeting `rag-api-v2` (`weight: 1`) and Rule 2 matching `/api/v1/query` with `backendRefs` weighted `90` (`rag-api-v1`) and `10` (`rag-api-v2`), plus a `ResponseHeaderModifier` filter (`X-Route-Policy: canary` / version confirmation) as needed.

### Verification
- **Method:** script / curl
- **Steps:**
  1. Send 20 requests to `https://<bigip-vip>/api/v1/query` with `-H "X-Canary: true"` and inspect `X-App-Version` and route response headers.
  2. Send 100 requests to `https://<bigip-vip>/api/v1/query` without the canary header and tally `v1` vs. `v2` responses.
  3. Verify BIG-IP CIS configuration remained untouched during the NGF `HTTPRoute` update.
- **Expected Outcome:** 20/20 canary requests return `v2` with expected response headers; the 100 standard requests show ~85–95% `v1` and ~5–15% `v2`, with `0` non-200 responses.
- **Required Integrations:** Lab validation runner with HTTP access to the BIG-IP VIP and `kubectl` read access to verify CIS resource stability.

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
- **Situation:** A pre-launch security audit uncovered three critical exposures: the internal `/admin/reindex` vector-database endpoint is reachable from the public BIG-IP VIP, traffic between BIG-IP and the NGF data plane traverses the cluster network in plaintext HTTP, and NGF connects to the sensitive RAG backend service without validating the backend TLS certificate.
- **Goals:**
  1. Isolate `/admin/reindex` from the external `Gateway` / `HTTPRoute` so external requests are denied (`403`/`404`) while internal cluster access remains functional.
  2. Enforce TLS re-encryption between BIG-IP (via CIS `TLSProfile` / server-side TLS) and the NGF `Gateway` HTTPS listener.
  3. Enforce upstream TLS verification from NGF to the sensitive RAG backend service using Gateway API `BackendTLSPolicy` with trusted CA validation.
- **Action:** Separate public vs. internal route exposure across `Gateway`/`HTTPRoute` boundaries so `/admin/reindex` cannot be reached externally, enable HTTPS termination on the NGF `Gateway` listener paired with CIS re-encryption settings, and bind a `BackendTLSPolicy` to the backend Service with the cluster's backend CA certificate.
- **Result:** External requests to `/admin/reindex` fail, public `/rag/` traffic succeeds, and every hop from client → BIG-IP → NGF → backend is encrypted and certificate-verified.

### Hints
- **Hint 1:** Address each hop independently: route isolation removes `/admin/reindex` from the external blast radius, CIS-to-NGF needs TLS enabled on both sides (BIG-IP server-side + NGF HTTPS listener), and NGF-to-backend trust is governed by a standard Gateway API TLS policy resource.
- **Hint 2:** Remove `/admin/reindex` from the public `HTTPRoute` (keeping an internal-only route/Gateway if needed), add an HTTPS listener with TLS secret on the NGF `Gateway` matched by CIS `TLSProfile` (`reencrypt`), and apply a `BackendTLSPolicy` targeting the RAG backend `Service` with the CA `ConfigMap`.

### Verification
- **Method:** curl / script
- **Steps:**
  1. Run `curl -sk -o /dev/null -w "%{http_code}" https://<bigip-vip>/admin/reindex` from the external client, and confirm `/admin/reindex` remains reachable internally inside the cluster.
  2. Run `curl -sk -o /dev/null -w "%{http_code}" https://<bigip-vip>/rag/` from the external client.
  3. Inspect the CIS `TLSProfile`/BIG-IP pool port (`443`/`8443`), NGF `Gateway` HTTPS listener status, and `BackendTLSPolicy` `Accepted=True` condition.
- **Expected Outcome:** External `/admin/reindex` returns `403` or `404` while internal access returns `200`; external `/rag/` returns `200`; BIG-IP-to-NGF uses TLS re-encryption and `BackendTLSPolicy` confirms verified upstream TLS.
- **Required Integrations:** Lab validation runner with external HTTP access to the BIG-IP VIP and `kubectl` access to CIS/NGF/Gateway API resources.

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
- **Situation:** In a post-Mythos threat landscape, AI-assisted vulnerability discovery has drastically compressed patch windows. A critical CVE affecting NGINX HTTP/2 frame handling and request parsing has just been disclosed. Your cluster is running unpatched NGF control-plane and NGINX data-plane containers with single-replica fragility and mismatched BIG-IP drain timing—and you must patch the entire tier under live traffic without dropping a single user request.
- **Goals:**
  1. Audit all running NGF control-plane and NGINX data-plane pods to identify every vulnerable pre-patch container image.
  2. Harden rollout resilience prior to patching by ensuring multi-replica HA, a `PodDisruptionBudget`, and graceful pod termination aligned with BIG-IP CIS `/nginx-ready` health probing.
  3. Execute a rolling upgrade to the patched NGF/NGINX release under continuous synthetic load with zero `5xx` errors and verify the CVE probe vector is mitigated.
- **Action:** Inventory deployed NGF and NGINX container images, fix availability/drain settings (`replicas`, `PodDisruptionBudget`, `terminationGracePeriodSeconds` / CIS probe cadence) so BIG-IP drains terminating NGF pods before closing connections, perform the upgrade to the patched NGF release while synthetic traffic runs against the BIG-IP VIP, and validate post-patch posture.
- **Result:** 100% of NGF control-plane and NGINX data-plane pods run the patched release, continuous traffic logs show zero dropped or `5xx` requests, and the CVE probe is neutralized.

### Hints
- **Hint 1:** Separate preparation from execution: if you upgrade a single-replica NGF deployment or terminate pods faster than BIG-IP CIS stops sending traffic to them, connections will drop regardless of the patch.
- **Hint 2:** Inspect `kubectl get pods -n nginx-gateway -o jsonpath='{.items[*].spec.containers[*].image}'`, set `replicas >= 2` with a `PodDisruptionBudget` (`minAvailable: 1`) and `preStop`/graceful drain exceeding the BIG-IP `/nginx-ready` check interval, then run `helm upgrade` to the patched chart/image while the continuous probe script runs.

### Verification
- **Method:** script
- **Steps:**
  1. Validation script inspects all running NGF control-plane and NGINX data-plane container images against the patched version target.
  2. Validation script verifies `PodDisruptionBudget` and HA replica count (`>= 2`).
  3. Validation script reviews the continuous `curl` log recorded during the upgrade window and sends the simulated malformed HTTP/2 / header CVE probe.
- **Expected Outcome:** 100% of NGF/NGINX pods match the patched version, HA/PDB checks pass, continuous load logs show `0` failed (`5xx`/connection reset) requests, and the CVE probe is safely rejected (`400`/`403` without worker crash).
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
- **Situation:** Automated scrapers and unauthenticated scripts are flooding `/api/v1/query` with high-rate bursts and known abusive `User-Agent` signatures (`rag-scraper/1.0`), exhausting worker CPU and degrading latency for real users. Because traffic arrives behind BIG-IP NAT, naive per-connection limits risk throttling the BIG-IP SNAT IP and locking out all legitimate users—while global rate limits would break static `/rag` asset loading.
- **Goals:**
  1. Block known malicious scraper signatures (`User-Agent: rag-scraper/1.0`) with `403` before requests reach `/api/v1/query` backend pods.
  2. Enforce an NGF `RateLimitPolicy` scoped strictly to the `rag-api` `HTTPRoute` and keyed on the preserved real client IP (not the BIG-IP SNAT address) so burst abuse returns `429`.
  3. Tune rate and burst thresholds so legitimate browser sessions on `/api/v1/query` and static `/rag` assets continue receiving `200`.
- **Action:** Implement header/signature blocking across the BIG-IP CIS / NGF edge-to-route path, attach a route-scoped NGF `RateLimitPolicy` using the preserved client IP key, and verify that abusive bursts are throttled individually without impacting normal users or static `/rag` pages.
- **Result:** Scraper signatures receive `403`, abusive single-client bursts receive `429`, static `/rag` routes remain unthrottled, and other legitimate clients continue receiving `200`.

### Hints
- **Hint 1:** Think carefully about two traps: applying a rate limit to the whole `Gateway` instead of the API `HTTPRoute` (which hurts static assets), and keying the rate limiter on `$remote_addr` when BIG-IP sits in front of NGF without client-IP awareness.
- **Hint 2:** Add a signature-blocking rule/policy matching `User-Agent: rag-scraper/1.0` returning `403`, and attach an NGF `RateLimitPolicy` targeting `rag-api` `HTTPRoute` using the preserved client IP variable/header (from Scenario 3's `NginxProxy` config) with tuned `rate` and `burst` settings.

### Verification
- **Method:** curl / script
- **Steps:**
  1. Send compliant requests to `https://<bigip-vip>/api/v1/query` and `https://<bigip-vip>/rag/` with a standard browser `User-Agent` and distinct client IP header.
  2. Send a request to `/api/v1/query` with `-A "rag-scraper/1.0"`.
  3. Send a rapid burst of 30 requests within 2 seconds from Client A while simultaneously sending compliant requests from Client B.
- **Expected Outcome:** Step 1 returns `200`; Step 2 returns `403`; Step 3 triggers `429` for Client A once the burst threshold is exceeded while Client B and `/rag/` continue returning `200`.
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
- **Situation:** An urgent developer pull request nearly deployed a staging `HTTPRoute` with a wildcard hostname (`*`), an unapproved `GatewayClass` reference, a cross-namespace `backendRef` lacking a `ReferenceGrant`, and an unencrypted CIS/Gateway listener override—threatening to hijack production RAG traffic on the BIG-IP VIP.
- **Goals:**
  1. Audit and remediate all Gateway API and CIS security violations in the pull request (removing wildcard hostnames, enforcing the approved `GatewayClass`, and restoring compliant TLS settings).
  2. Author a scoped `ReferenceGrant` in the target backend namespace to permit cross-namespace `HTTPRoute` → `Service` resolution without over-exposing other services.
  3. Prove guardrail enforcement by running the policy-as-code suite against both negative test fixtures and the remediated manifests, then confirming clean cluster reconciliation.
- **Action:** Inspect the broken manifests in the GitOps workspace, fix each Gateway API and CIS policy violation, create the minimal `ReferenceGrant` in the target namespace, run the automated validation suite, and apply the compliant manifests to verify clean status conditions.
- **Result:** Unsafe negative fixtures fail policy validation as designed, remediated manifests pass 100% of checks, and the cross-namespace `HTTPRoute` reconciles cleanly (`Accepted=True`, `ResolvedRefs=True`).

### Hints
- **Hint 1:** Remember that Kubernetes Gateway API blocks cross-namespace `backendRefs` by default unless the *target* namespace explicitly grants permission, and organizational policy-as-code rules enforce strict hostnames, approved `GatewayClass` names, and TLS hygiene.
- **Hint 2:** Replace `hostnames: ["*"]` with the explicit staging/app FQDN, set the approved NGF `GatewayClass`, add a `ReferenceGrant` in the backend namespace permitting `from` the `HTTPRoute`'s namespace `to` only the specific `Service`, and validate with the repo's policy script and `kubectl apply --dry-run=server`.

### Verification
- **Method:** script
- **Steps:**
  1. Execute the lab's policy-as-code validation script against the built-in negative test fixtures and the student's remediated manifest directory.
  2. Apply the remediated manifests and inspect `ReferenceGrant` plus `HTTPRoute` `Accepted` and `ResolvedRefs` conditions via `kubectl`.
  3. Send a test request to the validated route to confirm live resolution.
- **Expected Outcome:** All negative fixtures fail policy checks; the student's remediated manifests pass 100% of policy checks, report `Accepted=True` and `ResolvedRefs=True` in-cluster, and return HTTP `200`.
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
- **Situation:** Your RAG application serves two distinct inference backends: a low-latency model (`llm-fast`) for standard Q&A and a heavy reasoning model (`llm-pro`) for complex analysis, plus Server-Sent Events (SSE) token streaming on `/api/v1/stream`. Currently, SSE responses buffer until completion or disconnect at 60 seconds, all chat requests hit `llm-fast` regardless of model intent, and repeated short bursts suffer connection-setup latency to inference pods.
- **Goals:**
  1. Eliminate SSE token-streaming buffering stalls and premature 60-second timeouts on `/api/v1/stream` using NGF proxy/upstream policies.
  2. Configure AI model-tier routing on `/api/v1/chat` so requests carrying `X-Model-Tier: pro` route to `llm-pro` (or NGF `InferencePool` target) while standard queries route to `llm-fast`.
  3. Optimize upstream connection reuse (`UpstreamSettingsPolicy` keepalive tuning) at NGF so concurrent inference requests sustain low time-to-first-token (TTFT < 2s) without upstream connection churn.
- **Action:** Diagnose why NGINX buffers SSE chunks and times out long-running model generations, attach NGF `ProxySettingsPolicy` and `UpstreamSettingsPolicy` configurations to tune buffering, read timeouts, and upstream keepalives, and update the AI `HTTPRoute` rules to route selectively across `llm-fast` and `llm-pro`.
- **Result:** SSE tokens stream immediately (TTFT < 2s) past the default 60s window, `X-Model-Tier: pro` reaches `llm-pro` while default traffic hits `llm-fast`, and upstream connections are reused efficiently.

### Hints
- **Hint 1:** Separate three concerns at the NGF layer: response buffering/read timeouts for SSE streams, `HTTPRoute` header/attribute matching (or `InferencePool`) for model selection, and upstream connection pooling/keepalive for inference performance.
- **Hint 2:** Attach an NGF `ProxySettingsPolicy` (or `SnippetsFilter` where needed) disabling response buffering and extending `readTimeout` on `/api/v1/stream`, configure `UpstreamSettingsPolicy` with upstream keepalives, and bind `/api/v1/chat` `HTTPRoute` rules matching `X-Model-Tier: pro` → `llm-pro` with default fallback to `llm-fast`.

### Verification
- **Method:** curl / script
- **Steps:**
  1. Open an SSE stream to `https://<bigip-vip>/api/v1/stream` and measure time-to-first-token (TTFT) and full stream completion beyond 65 seconds.
  2. Send inference requests with `-H "X-Model-Tier: pro"` and without the header to `https://<bigip-vip>/api/v1/chat` and inspect the responding model identifier.
  3. Inspect NGF `ProxySettingsPolicy` and `UpstreamSettingsPolicy` `Accepted` status and run a 20-request concurrency check.
- **Expected Outcome:** TTFT arrives in `< 2s` and SSE completes past 65s without `504`; `X-Model-Tier: pro` returns `llm-pro` while default hits `llm-fast`; policies report `Accepted=True` with zero connection errors under concurrency.
- **Required Integrations:** Lab validation runner with HTTP/SSE client capability against the BIG-IP VIP and `kubectl` read access to NGF policy CRDs.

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
- **Situation:** Stress testing reveals that users and automated scripts are submitting multi-megabyte context payloads and rapid-fire concurrent requests to `/api/v1/chat`, triggering GPU worker OOMs on `llm-pro`. At the same time, callers have discovered they can reach internal model-telemetry and LoRA adapter management paths (`/v1/models/internal`) exposed on the same backend inference service.
- **Goals:**
  1. Enforce bounded request-body limits via NGF `ClientSettingsPolicy` so oversized multi-megabyte prompts fail fast with `413` at the NGF layer before touching GPU worker pods.
  2. Apply differentiated NGF `RateLimitPolicy` controls that strictly throttle burst requests targeting expensive `llm-pro` inference (`429`) while keeping standard `llm-fast` queries responsive (`200`).
  3. Block external access (`403`/`404`) to internal model-telemetry and LoRA management endpoints (`/v1/models/internal`) at the `HTTPRoute` / policy layer.
- **Action:** Configure NGF `ClientSettingsPolicy` with a strict maximum body size for chat routes, attach a targeted `RateLimitPolicy` on the `llm-pro` route/rule, and lock down `HTTPRoute` path matching/filters so `/v1/models/internal` cannot be invoked from the external BIG-IP VIP.
- **Result:** Valid RAG prompts succeed, oversized payloads are rejected at NGF (`413`) with zero backend pod impact, `llm-pro` bursts are throttled (`429`), and `/v1/models/internal` is unreachable externally.

### Hints
- **Hint 1:** Match each threat to the right NGF control: payload size belongs in client settings, differentiated model-tier throttling belongs in route-targeted rate limiting, and internal path exposure belongs in `HTTPRoute` matching or explicit deny rules.
- **Hint 2:** Attach an NGF `ClientSettingsPolicy` with `body.maxSize` (e.g., `64k` or `128k`) to the inference `Gateway`/`HTTPRoute`, attach a stricter `RateLimitPolicy` to the `llm-pro` route (keeping a looser limit on `llm-fast`), and remove or explicitly reject `/v1/models/internal` in the external `HTTPRoute`.

### Verification
- **Method:** curl / script
- **Steps:**
  1. Submit a valid 2 KB JSON prompt to `https://<bigip-vip>/api/v1/chat` (default `llm-fast`).
  2. Submit a 2 MB JSON payload to `https://<bigip-vip>/api/v1/chat` and inspect backend pod logs to verify the request never reached the LLM container.
  3. Send a burst of 15 concurrent requests with `-H "X-Model-Tier: pro"` while simultaneously sending normal requests to `llm-fast`.
  4. Request `https://<bigip-vip>/v1/models/internal`.
- **Expected Outcome:** Step 1 returns `200`; Step 2 returns `413 Payload Too Large` at NGF with zero log entries on the backend pod; Step 3 triggers `429` on `llm-pro` bursts while `llm-fast` continues returning `200`; Step 4 returns `403` or `404`.
- **Required Integrations:** Lab validation runner with HTTP access to the BIG-IP VIP and `kubectl` pod log/metric inspection.

### Scoring
| Hints Used | Points |
|---|---|
| None | 10 |
| Hint 1 | 8 |
| Hint 2 | 5 |
