# Beyond Ingress: Kubernetes Traffic with Gateway API, BIG-IP CIS, and NGINX Gateway Fabric — Answer Key & Hints Guide

> **Target Lab**: `beyond-ingress-gateway-api`  
> **Framework**: F5 AppWorld Lab Framework (`f5-aw-lab-framework`)  
> **Total Assessments**: 30 knowledge-check questions (3 per ticket) + 10 outcome verification checklists across 10 tickets (30 points per ticket)  
> **Scoring Policy**:
> - **Equal Ticket Weighting**: Every ticket (`01` through `10`) is worth **30 points** (**300 points** across all 10 tickets):
>   - **3-Question Tickets (Tickets 01–10)**: **10 points** per question (`8` pts after Hint 1 `-2`; `5` pts after Hint 2 `-3`, cumulative `-5`)
> - **Outcome Verification Blocks (`:::validation` — 0 pts)**:
>   - Each ticket includes a 3-check `:::validation` block aligned with its 3 Mission Goals, backed by `provider.type: nginx` (`baseUrl: http://127.0.0.1:9090` -> `infrastructure/lab05-verifier.py`). Clicking **Verify** / **Re-check** executes live cluster/HTTP/policy probes (`/verify/tXX/...`, HTTP `200` on pass) without altering the 30-point `:::test` budget.
> - **Failed Attempts & Skipped Steps**:
>   - **Failed attempt**: **0 points** (costs nothing; student may retry until first pass)
>   - **Skipped step**: **0 points** (locks step as skipped)
>   - **Only the first pass counts**: Once passed (or skipped), the step is locked.
> - **Completion Bonus**: **+10 points** awarded when all 10 tickets are completed (`scoring.completion_bonus: 10`)
> - **Total Lab Max Score**: **310 points** (300 ticket points + 10 completion bonus)
> - **Answer Immutability & Persistence**: Passed or skipped steps are permanently locked and visually restored upon navigating back.

---

## Quick Reference Summary Table

| Ticket | Question / Check Topic | Type | Hints Available | Correct Selection / Accepted Answer | Max Pts |
| :--- | :--- | :---: | :---: | :--- | :---: |
| **01 – CIS Ingress Sprawl** | Q1: Conflicting namespace / Ingress | Free-Resp | 2 (-2 pt, -3 pt) | Keywords (min 1): `legacy-web`, `ingress` | 10 |
| | Q2: CIS VirtualServer 503 root causes | Checklist | 2 (-2 pt, -3 pt) | Options 1, 2, 3: Incorrect `servicePort`, mismatched health monitor path/protocol, incorrect `poolMemberType` | 10 |
| | Q3: Edge HTTP-to-HTTPS redirect setting | MC | 2 (-2 pt, -3 pt) | Option 2: `tls.httpTraffic: redirect` | 10 |
| **02 – Gateway API Ownership** | Q1: Label-restricted route attachment | MC | 2 (-2 pt, -3 pt) | Option 3: `spec.listeners[].allowedRoutes.namespaces.from: Selector with matchLabels` | 10 |
| | Q2: Zero-downtime Ingress-to-NGF order | Ordering | 2 (-2 pt, -3 pt) | 1. Deploy NGF Gateway &rarr; 2. Create `rag-web` HTTPRoute &rarr; 3. Verify status & HTTP 200 &rarr; 4. Delete legacy Ingress | 10 |
| | Q3: Rejected route `Reason` string | Free-Resp | 2 (-2 pt, -3 pt) | Keywords (min 1): `NotAllowedByListeners` | 10 |
| **03 – CIS & NGF GatewayLink** | Q1: Why GatewayLink targets NGF pods | MC | 2 (-2 pt, -3 pt) | Option 2: `To decouple perimeter BIG-IP pool updates from ephemeral app-pod churn...` | 10 |
| | Q2: `NginxProxy` health & client-IP alignment | Checklist | 2 (-2 pt, -3 pt) | Options 1, 2: Align BIG-IP monitor with `/nginx-ready`, configure `rewriteClientIP` on `NginxProxy` | 10 |
| | Q3: Preserved metadata at `/rag/whoami` | Free-Resp | 2 (-2 pt, -3 pt) | Keywords (min 1): `Host`, `client`, `X-Forwarded-For` | 10 |
| **04 – Gateway API Canary** | Q1: `X-Canary: true` rule precedence | MC | 2 (-2 pt, -3 pt) | Option 1: `Because Gateway API evaluates most-specific matches (path + header) ahead of path-only matches...` | 10 |
| | Q2: `backendRefs` traffic split field | Free-Resp | 2 (-2 pt, -3 pt) | Keywords (min 1): `weight` | 10 |
| | Q3: Canary response-header filter | MC | 2 (-2 pt, -3 pt) | Option 2: `ResponseHeaderModifier` | 10 |
| **05 – Zero-Trust & E2E TLS** | Q1: Isolating `/admin/reindex` | MC | 2 (-2 pt, -3 pt) | Option 2: `Remove /admin/reindex from the external HTTPRoute and bind administrative routes only to a separate internal-only Gateway/listener` | 10 |
| | Q2: BIG-IP &harr; NGF TLS re-encryption | Checklist | 2 (-2 pt, -3 pt) | Options 1, 2: HTTPS listener with TLS Secret on NGF Gateway, CIS `TLSProfile` / server-side TLS toward NGF | 10 |
| | Q3: Upstream backend TLS validation CRD | Free-Resp | 2 (-2 pt, -3 pt) | Keywords (min 1): `BackendTLSPolicy` | 10 |
| **06 – Post-Mythos CVE Patching** | Q1: Auditing NGF/NGINX image tags | Free-Resp | 2 (-2 pt, -3 pt) | Keywords (min 1): `nginx-gateway`, `image` | 10 |
| | Q2: Zero-downtime rolling patch order | Ordering | 2 (-2 pt, -3 pt) | 1. Audit images & start monitoring &rarr; 2. Verify HA/PDB/drain &rarr; 3. Run `helm upgrade` &rarr; 4. Verify patched images, zero 5xx, CVE mitigated | 10 |
| | Q3: Why drain delay prevents 5xx drops | MC | 2 (-2 pt, -3 pt) | Option 1: `It gives BIG-IP time to detect the pod is draining/unready and remove it from the active pool before NGINX closes existing sockets` | 10 |
| **07 – Scraper & Burst Mitigation** | Q1: HTTP status for blocked scraper UA | MC | 2 (-2 pt, -3 pt) | Option 3: `403 Forbidden` | 10 |
| | Q2: Scoped `RateLimitPolicy` design | Checklist | 2 (-2 pt, -3 pt) | Options 1, 2: Target `rag-api` `HTTPRoute` specifically, key on preserved real client IP | 10 |
| | Q3: Excess burst HTTP status code | Free-Resp | 2 (-2 pt, -3 pt) | Keywords (min 1): `429` | 10 |
| **08 – GitOps Policy Guardrails** | Q1: PR #418 security/governance defects | Checklist | 2 (-2 pt, -3 pt) | Options 1, 2, 3: Wildcard hostname (`*`), unapproved `GatewayClass`, unencrypted/non-compliant listener TLS override | 10 |
| | Q2: `ReferenceGrant` target namespace | MC | 2 (-2 pt, -3 pt) | Option 2: `In rag-shared (the target Service's namespace)` | 10 |
| | Q3: Condition transitioning to `True` | Free-Resp | 2 (-2 pt, -3 pt) | Keywords (min 1): `ResolvedRefs` | 10 |
| **09 – AI Routing & Streaming** | Q1: Proxy changes for SSE streaming | Checklist | 2 (-2 pt, -3 pt) | Options 1, 2: Disable upstream response buffering, extend upstream read timeout past 60s | 10 |
| | Q2: GAIE `backendRef` kind for inference | Free-Resp | 2 (-2 pt, -3 pt) | Keywords (min 1): `InferencePool` | 10 |
| | Q3: Upstream keepalive pooling CRD | MC | 2 (-2 pt, -3 pt) | Option 2: `UpstreamSettingsPolicy` | 10 |
| **10 – AI Inference Hardening** | Q1: Policy rejecting 2 MB prompts (`413`) | MC | 2 (-2 pt, -3 pt) | Option 2: `ClientSettingsPolicy (body.maxSize)` | 10 |
| | Q2: GAIE priority & shedding mode | Free-Resp | 2 (-2 pt, -3 pt) | Keywords (min 2): `InferenceObjective`, `FailClose` | 10 |
| | Q3: Verifying internal lock & 413 cutoff | Checklist | 2 (-2 pt, -3 pt) | Options 1, 2: External `/v1/models/internal` returns `403`/`404`, backend LLM pod logs show zero entries on 2 MB `413` | 10 |

---

## Detailed Ticket-by-Ticket Answers, Hints, and Explanations

### Ticket 01: Untangling Ingress Sprawl at the BIG-IP CIS Edge (30 pts)

> **Persona**: Network Engineer

* **Test 1 (Free-response — 10 pts)**:
  * **Question**: *Goal 1 — Which conflicting namespace and Ingress resource name was competing with the RAG application for the shared host?*
  * **Accepted Keywords** (`min_keywords: 1`): `legacy-web`, `ingress`
  * **Hints**:
    - **Hint 1** (-2 pts): List Ingress objects across every namespace and inspect their spec.rules[].host entries for collisions.
    - **Hint 2** (-3 pts): Run `kubectl get ingress -A -o wide` and inspect the duplicate host entry inside the `legacy-web` namespace.
  * **Explanation**: Removing the overlapping Ingress rule in `legacy-web` eliminates non-deterministic host/path collisions before Gateway API migration.

* **Test 2 (Checklist — 10 pts)**:
  * **Question**: *Goal 2 — Which CIS VirtualServer and health-monitor mismatches caused BIG-IP pool members to fail with 503 errors? (Select all that apply)*
  * **Answer Key / Correct Values**: Indices `[0, 1, 2]`
    - `Incorrect target servicePort / endpoint port on the VirtualServer pool`
    - `Mismatched health monitor probe path or protocol against the NGINX readiness endpoint`
    - `Incorrect poolMemberType for the cluster's CNI/NodePort networking model`
  * **Hints**:
    - **Hint 1** (-2 pts): Compare what BIG-IP CIS logs say it is pushing to AS3/BIG-IP against the actual Service ports and health endpoint exposed by NGINX.
    - **Hint 2** (-3 pts): Check CIS controller logs (`kubectl logs` in the CIS namespace) and verify `servicePort`, `healthMonitors[].path`, and `poolMemberType` on the VirtualServer.
  * **Explanation**: BIG-IP pool members mark down (returning 503) when CIS monitors the wrong port, wrong readiness path, or incompatible poolMemberType.

* **Test 3 (Multiple-choice — 10 pts)**:
  * **Question**: *Goal 3 — Once a CIS TLSProfile is referenced on the VirtualServer, which setting enforces automatic HTTP-to-HTTPS redirection at the BIG-IP edge?*
  * **Answer Key / Correct Value**: Index `1` (`tls.httpTraffic: redirect`)
  * **Hints**:
    - **Hint 1** (-2 pts): Look at how the CIS VirtualServer CRD controls plaintext HTTP behavior when a TLSProfile is attached.
    - **Hint 2** (-3 pts): Check the VirtualServer `spec` or `TLSProfile` documentation for `httpTraffic: redirect`.
  * **Explanation**: Setting `httpTraffic: redirect` on the CIS VirtualServer/TLSProfile instructs BIG-IP to issue a 301/302/308 redirect from HTTP to HTTPS.

* **Outcome Verification Check (`:::validation` — 0 pts)**:
  * **Title**: *Check Your Work — BIG-IP CIS Edge Stability*
  * **Checks**:
    1. `/verify/t01/rag-health-https` (`200`): 20 sequential HTTPS requests to `https://{{ bigip_vip }}/rag/health` return HTTP 200.
    2. `/verify/t01/rag-health-redirect` (`200`): HTTP requests to `http://{{ bigip_vip }}/rag/health` redirect to HTTPS (301/308).
    3. `/verify/t01/cis-virtualserver-status` (`200`): CIS VirtualServer reports `Status: Ok` with zero duplicate Ingress host collisions.

---

### Ticket 02: Separating Platform Ownership from App Routing with Gateway API & NGF (30 pts)

> **Persona**: DevOps Engineer

* **Test 1 (Multiple-choice — 10 pts)**:
  * **Question**: *Goal 1 — Which Gateway listener configuration restricts HTTPRoute attachment exclusively to namespaces bearing a specific platform-approved label?*
  * **Answer Key / Correct Value**: Index `2` (`spec.listeners[].allowedRoutes.namespaces.from: Selector with matchLabels`)
  * **Hints**:
    - **Hint 1** (-2 pts): Think about how Gateway API allows a centralized Gateway in an infrastructure namespace to accept routes from multiple approved app namespaces—but not arbitrary ones.
    - **Hint 2** (-3 pts): Inspect `spec.listeners[].allowedRoutes.namespaces` in the Gateway API spec; `from: Selector` pairs with `selector.matchLabels`.
  * **Explanation**: Using `from: Selector` with `matchLabels` allows the platform team to centrally control which labeled application namespaces can attach routes to the shared Gateway.

* **Test 2 (Ordering — 10 pts)**:
  * **Question**: *Goal 2 — Place the migration steps in the proper order to transition `rag-web` from legacy Ingress to NGF Gateway API without dropping traffic.*
  * **Answer Key / Correct Sequence**: `[1, 3, 2, 0]`
    1. `Deploy the NGF Gateway with TLS listener and allowedRoutes selector` (Index `1`)
    2. `Create the rag-web HTTPRoute referencing the Gateway via parentRefs` (Index `3`)
    3. `Verify HTTPRoute reports Accepted=True and ResolvedRefs=True and serves HTTP 200` (Index `2`)
    4. `Delete the legacy rag-web Ingress resource` (Index `0`)
  * **Hints**:
    - **Hint 1** (-2 pts): Never delete the legacy route before the new Gateway API control plane has accepted and programmed the replacement route.
    - **Hint 2** (-3 pts): First stand up the `Gateway`, next attach the `HTTPRoute`, verify its status and HTTP 200 response, and finally retire the legacy `Ingress`.
  * **Explanation**: Establishing and verifying the Gateway and HTTPRoute before deleting the legacy Ingress prevents a cutover outage.

* **Test 3 (Free-response — 10 pts)**:
  * **Question**: *Goal 3 — What `Reason` string appears in the `Accepted=False` status condition of the unauthorized `untrusted-dev` HTTPRoute when the Gateway rejects it?*
  * **Accepted Keywords** (`min_keywords: 1`): `NotAllowedByListeners`
  * **Hints**:
    - **Hint 1** (-2 pts): Apply or inspect the test HTTPRoute in `untrusted-dev` with `kubectl describe httproute` and examine `Status.Parents[].Conditions`.
    - **Hint 2** (-3 pts): Look at the `Reason` field under the `Accepted` condition (`Accepted: False`) returned by NGF.
  * **Explanation**: Gateway API controllers set `Accepted: False` with reason `NotAllowedByListeners` when a route violates the Gateway listener's `allowedRoutes` policy.

* **Outcome Verification Check (`:::validation` — 0 pts)**:
  * **Title**: *Check Your Work — Gateway API Role Separation*
  * **Checks**:
    1. `/verify/t02/ngf-gateway-programmed` (`200`): NGF Gateway reports `Programmed=True` and `Accepted=True`.
    2. `/verify/t02/rag-web-httproute` (`200`): `rag-web` HTTPRoute serves HTTP 200 and legacy `rag-web` Ingress is retired.
    3. `/verify/t02/untrusted-route-rejected` (`200`): Unauthorized HTTPRoute in `untrusted-dev` is rejected with `NotAllowedByListeners`.

---

### Ticket 03: Bridging BIG-IP CIS and NGINX Gateway Fabric with GatewayLink (30 pts)

> **Persona**: Network Engineer

* **Test 1 (Multiple-choice — 10 pts)**:
  * **Question**: *Goal 1 — Why does GatewayLink (`ExternalLoadBalancer`) point BIG-IP CIS at NGF data-plane endpoints instead of directly at application pod IPs?*
  * **Answer Key / Correct Value**: Index `1` (`To decouple perimeter BIG-IP pool updates from ephemeral app-pod churn while letting NGF manage dynamic L7 routing inside the cluster`)
  * **Hints**:
    - **Hint 1** (-2 pts): Consider what happens to BIG-IP AS3 declarations when 200 microservice pods scale up and down every minute.
    - **Hint 2** (-3 pts): GatewayLink gives BIG-IP a stable data-plane target (the NGF proxy tier), isolating app-pod volatility behind NGF.
  * **Explanation**: GatewayLink stabilizes the BIG-IP control plane by tracking the NGF data plane while NGF dynamically routes to shifting application pods.

* **Test 2 (Checklist — 10 pts)**:
  * **Question**: *Goal 2 — Which two NGF `NginxProxy` / GatewayLink alignments ensure BIG-IP CIS sees healthy NGF pods and NGF preserves the real client IP? (Select 2)*
  * **Answer Key / Correct Values**: Indices `[0, 1]`
    - `Align BIG-IP health monitoring with NGF's /nginx-ready readiness endpoint`
    - `Configure rewriteClientIP (PROXY protocol or trusted X-Forwarded-For header addresses) on NginxProxy`
  * **Hints**:
    - **Hint 1** (-2 pts): Think about what BIG-IP needs in order to verify NGF proxy readiness, and what NGINX needs in order to trust an upstream proxy's client IP.
    - **Hint 2** (-3 pts): Check `NginxProxy` `spec.telemetry` / `spec.rewriteClientIP` and the NGF readiness probe path `/nginx-ready`.
  * **Explanation**: BIG-IP monitors `/nginx-ready` to drain/route accurately, and `NginxProxy` `rewriteClientIP` ensures NGF extracts the real client IP instead of BIG-IP's SNAT IP.

* **Test 3 (Free-response — 10 pts)**:
  * **Question**: *Goal 3 — After sending a request through `https://{{ bigip_vip }}/rag/whoami`, which two HTTP metadata elements must match the caller's original request rather than BIG-IP's internal SNAT or Service IP?*
  * **Accepted Keywords** (`min_keywords: 1`): `Host`, `client`, `X-Forwarded-For`
  * **Hints**:
    - **Hint 1** (-2 pts): Inspect the JSON/text output from `/rag/whoami` and verify what NGF needs for `HTTPRoute` matching and what downstream audit logs need for source identity.
    - **Hint 2** (-3 pts): Confirm both the `Host` header and the preserved `client` IP (`X-Forwarded-For` / `X-Real-IP`) match the originating client.
  * **Explanation**: Preserving both `Host` and client IP (`X-Forwarded-For` / `X-Real-IP`) enables accurate NGF `HTTPRoute` matching and downstream logging/rate-limiting.

* **Outcome Verification Check (`:::validation` — 0 pts)**:
  * **Title**: *Check Your Work — GatewayLink Bridge*
  * **Checks**:
    1. `/verify/t03/ngf-externalloadbalancer-ready` (`200`): `ExternalLoadBalancer` resource status is `Ready` and BIG-IP pool targets NGF data-plane pods.
    2. `/verify/t03/bigip-nginx-ready-monitor` (`200`): BIG-IP pool health monitor passes against NGF `/nginx-ready`.
    3. `/verify/t03/rag-whoami-echo` (`200`): `GET https://{{ bigip_vip }}/rag/whoami` echoes preserved `Host` and client IP.

---

### Ticket 04: Executing a Zero-Downtime Canary Cutover with Gateway API Traffic Splitting (30 pts)

> **Persona**: DevOps Engineer

* **Test 1 (Multiple-choice — 10 pts)**:
  * **Question**: *Goal 1 — Why must the `X-Canary: true` rule remain distinct from (and higher priority than) the general `/api/v1/query` rule in `HTTPRoute`?*
  * **Answer Key / Correct Value**: Index `0` (`Because Gateway API evaluates most-specific matches (path + header) ahead of path-only matches so QA traffic bypasses the 90/10 split`)
  * **Hints**:
    - **Hint 1** (-2 pts): Think about Gateway API rule precedence when two rules match the same path prefix, and one also adds a header match.
    - **Hint 2** (-3 pts): Rule 1 matches both `/api/v1/query` and `X-Canary: true` (targeting `rag-api-v2` only), whereas Rule 2 matches `/api/v1/query` alone with 90/10 weights.
  * **Explanation**: Gateway API prioritizes the more specific match (path + header), ensuring QA traffic deterministically hits `rag-api-v2` while other users hit the 90/10 split.

* **Test 2 (Free-response — 10 pts)**:
  * **Question**: *Goal 2 — In a Gateway API `HTTPRoute`, which field inside each entry of `backendRefs` controls the 90/10 traffic distribution between `rag-api-v1` and `rag-api-v2`?*
  * **Accepted Keywords** (`min_keywords: 1`): `weight`
  * **Hints**:
    - **Hint 1** (-2 pts): Look at the schema of `spec.rules[].backendRefs[]` in Kubernetes Gateway API.
    - **Hint 2** (-3 pts): Each service reference accepts a numeric `weight` field (e.g., `weight: 90` and `weight: 10`).
  * **Explanation**: Setting `weight: 90` on `rag-api-v1` and `weight: 10` on `rag-api-v2` natively splits traffic at NGF without touching BIG-IP CIS.

* **Test 3 (Multiple-choice — 10 pts)**:
  * **Question**: *Goal 3 — Which built-in Gateway API `HTTPRoute` filter adds `X-Route-Policy: canary` to responses returned from the canary backend?*
  * **Answer Key / Correct Value**: Index `1` (`ResponseHeaderModifier`)
  * **Hints**:
    - **Hint 1** (-2 pts): Distinguish filters that alter inbound requests sent to the backend from filters that alter outbound responses returned to the client.
    - **Hint 2** (-3 pts): Use `type: ResponseHeaderModifier` under `spec.rules[].filters[]` with `add` or `set`.
  * **Explanation**: `ResponseHeaderModifier` injects or updates headers on HTTP responses sent back to the client, aiding canary verification.

* **Outcome Verification Check (`:::validation` — 0 pts)**:
  * **Title**: *Check Your Work — Portable Canary Cutover*
  * **Checks**:
    1. `/verify/t04/canary-header-100pct` (`200`): 20 requests with `X-Canary: true` return `rag-api-v2` (100%) and `X-Route-Policy` header.
    2. `/verify/t04/canary-weighted-90-10` (`200`): 100 standard requests distribute ~90% to `v1` and ~10% to `v2` with zero errors.
    3. `/verify/t04/cis-unchanged` (`200`): BIG-IP CIS `VirtualServer` / `ExternalLoadBalancer` remained unchanged.

---

### Ticket 05: Enforcing Zero-Trust Ingress Boundaries & End-to-End TLS Across CIS and NGF (30 pts)

> **Persona**: SecOps Engineer

* **Test 1 (Multiple-choice — 10 pts)**:
  * **Question**: *Goal 1 — What is the cleanest Gateway API pattern to keep `/admin/reindex` reachable internally while ensuring it is never exposed on the public BIG-IP VIP?*
  * **Answer Key / Correct Value**: Index `1` (`Remove /admin/reindex from the external HTTPRoute and bind administrative routes only to a separate internal-only Gateway/listener`)
  * **Hints**:
    - **Hint 1** (-2 pts): Think about blast-radius isolation between public edge listeners and internal-only cluster listeners.
    - **Hint 2** (-3 pts): Keep `/admin/reindex` off any `HTTPRoute` attached to the GatewayLink-exposed external `Gateway`, serving it only internally.
  * **Explanation**: Separating external and internal Gateways guarantees administrative routes cannot be reached from the public BIG-IP VIP.

* **Test 2 (Checklist — 10 pts)**:
  * **Question**: *Goal 2 — Which two configurations must align to achieve TLS re-encryption between BIG-IP (CIS) and NGF? (Select 2)*
  * **Answer Key / Correct Values**: Indices `[0, 1]`
    - `An HTTPS listener with a valid TLS certificate Secret on the NGF Gateway`
    - `A CIS TLSProfile / server-side TLS configuration instructing BIG-IP to connect to NGF's HTTPS port over TLS`
  * **Hints**:
    - **Hint 1** (-2 pts): Re-encryption requires TLS termination on BIG-IP AND a fresh TLS session initiated by BIG-IP to NGF.
    - **Hint 2** (-3 pts): Verify NGF's `Gateway` has an HTTPS listener with `certificateRefs`, and CIS configures BIG-IP server-side SSL toward NGF's TLS port.
  * **Explanation**: BIG-IP re-encryption terminates client TLS at the edge and initiates an encrypted TLS connection to NGF's HTTPS listener.

* **Test 3 (Free-response — 10 pts)**:
  * **Question**: *Goal 3 — Which Kubernetes Gateway API resource kind did you apply so NGF verifies the RAG backend Service's TLS certificate against the cluster CA?*
  * **Accepted Keywords** (`min_keywords: 1`): `BackendTLSPolicy`
  * **Hints**:
    - **Hint 1** (-2 pts): Look for the standard Gateway API policy resource that attaches to a backend `Service` (`targetRefs`) and references a CA `ConfigMap` (`caCertificateRefs`).
    - **Hint 2** (-3 pts): Check `kubectl get backendtlspolicy -A` and inspect its `Accepted=True` condition.
  * **Explanation**: `BackendTLSPolicy` defines upstream TLS validation (hostname + CA certificates) from the Gateway (NGF) to backend Kubernetes Services.

* **Outcome Verification Check (`:::validation` — 0 pts)**:
  * **Title**: *Check Your Work — Zero-Trust & End-to-End TLS*
  * **Checks**:
    1. `/verify/t05/admin-reindex-isolated` (`200`): External curl to `https://{{ bigip_vip }}/admin/reindex` returns `403` or `404` (internal access remains `200`).
    2. `/verify/t05/cis-ngf-reencrypt` (`200`): CIS `TLSProfile` / BIG-IP pool connects to NGF over encrypted HTTPS listener.
    3. `/verify/t05/backend-tls-accepted` (`200`): `BackendTLSPolicy` reports `Accepted=True` and external `/rag/` returns HTTP `200`.

---

### Ticket 06: Rapid Post-Mythos CVE Remediation — Upgrading NGINX & NGF with Zero Dropped Requests (30 pts)

> **Persona**: DevSecOps Engineer

* **Test 1 (Free-response — 10 pts)**:
  * **Question**: *Goal 1 — Which Kubernetes namespace and command/JSONPath strategy did you inspect to confirm every NGF control-plane and NGINX data-plane container image tag?*
  * **Accepted Keywords** (`min_keywords: 1`): `nginx-gateway`, `image`
  * **Hints**:
    - **Hint 1** (-2 pts): Use `kubectl get pods` in the NGF system namespace and print each container's image field.
    - **Hint 2** (-3 pts): Run `kubectl get pods -n nginx-gateway -o jsonpath='{.items[*].spec.containers[*].image}'` before and after upgrading.
  * **Explanation**: Auditing both control-plane and data-plane container images in `nginx-gateway` ensures no stale unpatched NGINX pods remain.

* **Test 2 (Ordering — 10 pts)**:
  * **Question**: *Goal 2 — Order the operational steps to upgrade NGINX and NGF behind BIG-IP CIS with zero dropped requests.*
  * **Answer Key / Correct Sequence**: `[3, 1, 0, 2]`
    1. `Audit current NGF/NGINX container images and start background synthetic traffic monitoring` (Index `3`)
    2. `Verify replicas >= 2, PodDisruptionBudget, and graceful termination drain time exceed BIG-IP CIS /nginx-ready probe interval` (Index `1`)
    3. `Run helm upgrade to roll out the patched NGF control-plane and NGINX data-plane release` (Index `0`)
    4. `Verify 100% of pods run the patched image, zero 5xx errors appeared in synthetic traffic, and the CVE probe is mitigated` (Index `2`)
  * **Hints**:
    - **Hint 1** (-2 pts): You must harden HA and drain timing before triggering pod replacements, or BIG-IP will send traffic to terminating pods.
    - **Hint 2** (-3 pts): Audit & start monitoring &rarr; Harden HA/PDB/draining &rarr; Execute `helm upgrade` &rarr; Verify images, zero drops, and CVE probe.
  * **Explanation**: Scaling to HA with PDB and aligning termination grace periods with BIG-IP health checks prevents blackholed requests during rolling updates.

* **Test 3 (Multiple-choice — 10 pts)**:
  * **Question**: *Goal 3 — Why did aligning `terminationGracePeriodSeconds` / `preStop` sleep with BIG-IP's `/nginx-ready` monitor prevent 5xx errors during the rolling upgrade?*
  * **Answer Key / Correct Value**: Index `0` (`It gives BIG-IP time to detect the pod is draining/unready and remove it from the active pool before NGINX closes existing sockets`)
  * **Hints**:
    - **Hint 1** (-2 pts): Consider the race condition between Kubernetes terminating a pod (`SIGTERM`) and BIG-IP's next scheduled health check.
    - **Hint 2** (-3 pts): Without a drain delay longer than the BIG-IP monitor interval, BIG-IP may forward new requests to a pod that already shut down.
  * **Explanation**: Graceful draining ensures BIG-IP marks the terminating NGF pod down via health probes while in-flight requests finish cleanly.

* **Outcome Verification Check (`:::validation` — 0 pts)**:
  * **Title**: *Check Your Work — Zero-Downtime Post-Mythos Patch*
  * **Checks**:
    1. `/verify/t06/ngf-patched-images` (`200`): 100% of NGF and NGINX pods in `{{ ngf_namespace }}` run the patched image version.
    2. `/verify/t06/ngf-ha-pdb` (`200`): NGF deployment has `replicas >= 2` and an active `PodDisruptionBudget`.
    3. `/verify/t06/cve-probe-zero-drops` (`200`): Continuous load log records 0 dropped/5xx requests and CVE probe is mitigated.

---

### Ticket 07: Mitigating Automated Scrapers & Burst Abuse Across BIG-IP CIS and NGF (30 pts)

> **Persona**: SecOps Engineer

* **Test 1 (Multiple-choice — 10 pts)**:
  * **Question**: *Goal 1 — What HTTP status code should the proxy/fabric layer return when rejecting known abusive `User-Agent: rag-scraper/1.0` requests before they reach backend pods?*
  * **Answer Key / Correct Value**: Index `2` (`403 Forbidden`)
  * **Hints**:
    - **Hint 1** (-2 pts): Choose the standard HTTP client-error status indicating policy rejection rather than an upstream server crash.
    - **Hint 2** (-3 pts): Configure the rule/policy matching `User-Agent: rag-scraper/1.0` to return `403`.
  * **Explanation**: Returning `403 Forbidden` cleanly blocks known malicious signatures at the proxy/fabric tier without hitting application pods.

* **Test 2 (Checklist — 10 pts)**:
  * **Question**: *Goal 2 — Which two NGF `RateLimitPolicy` design choices prevent collateral outages for legitimate users and static `/rag/` pages? (Select 2)*
  * **Answer Key / Correct Values**: Indices `[0, 1]`
    - `Target RateLimitPolicy (targetRefs) specifically at the rag-api HTTPRoute instead of the shared Gateway`
    - `Key the rate limit on the preserved real client IP (from NginxProxy client-IP rewriting) rather than the upstream BIG-IP SNAT IP`
  * **Hints**:
    - **Hint 1** (-2 pts): Think about scope (`Gateway` vs. `HTTPRoute`) and client identity behind an upstream BIG-IP ADC.
    - **Hint 2** (-3 pts): Targeting `rag-api` `HTTPRoute` leaves `/rag/` untouched, and using the preserved client IP prevents one abuser behind BIG-IP SNAT from triggering 429s for everyone.
  * **Explanation**: Route-scoped `RateLimitPolicy` plus preserved client-IP keying isolates abuse to the offending caller on the API route only.

* **Test 3 (Free-response — 10 pts)**:
  * **Question**: *Goal 3 — During the concurrent multi-client burst test, which HTTP status code does Client A receive once it exceeds the burst limit while Client B continues receiving `200`?*
  * **Accepted Keywords** (`min_keywords: 1`): `429`
  * **Hints**:
    - **Hint 1** (-2 pts): Check the standard HTTP status code returned by NGINX / NGF `RateLimitPolicy` when a client exceeds its configured request rate.
    - **Hint 2** (-3 pts): Observe the curl output from Client A's 30-request burst: initial permitted requests return `200`, followed by HTTP `429`.
  * **Explanation**: NGF `RateLimitPolicy` rejects excess requests from the offending client with `429 Too Many Requests` while other clients stay at `200`.

* **Outcome Verification Check (`:::validation` — 0 pts)**:
  * **Title**: *Check Your Work — Scraper & Burst Protection*
  * **Checks**:
    1. `/verify/t07/rag-normal-200` (`200`): Standard browser requests to `/api/v1/query` and `/rag/` return HTTP `200`.
    2. `/verify/t07/rag-scraper-403` (`200`): Requests with `User-Agent: rag-scraper/1.0` are blocked with HTTP `403`.
    3. `/verify/t07/burst-429-isolated` (`200`): Client A 30-request burst triggers HTTP `429` while Client B and `/rag/` remain at `200`.

---

### Ticket 08: Enforcing Policy-as-Code Guardrails for Gateway API & CIS Manifests (30 pts)

> **Persona**: DevSecOps Engineer

* **Test 1 (Checklist — 10 pts)**:
  * **Question**: *Goal 1 — Which security and governance defects in PR #418 had to be remediated before the manifests could pass policy-as-code validation? (Select all that apply)*
  * **Answer Key / Correct Values**: Indices `[0, 1, 2]`
    - `Wildcard hostname (*) that risked matching/hijacking unintended production domains`
    - `Unapproved GatewayClass reference`
    - `Unencrypted / non-compliant listener TLS override`
  * **Hints**:
    - **Hint 1** (-2 pts): Review the CI failure report and run the policy validation script to see each rule violated by PR #418.
    - **Hint 2** (-3 pts): Replace `hostnames: ["*"]` with an explicit FQDN, use the approved `nginx` GatewayClass, and restore compliant TLS settings.
  * **Explanation**: Policy-as-code guardrails block wildcard hostnames, unapproved GatewayClasses, and insecure listener overrides before they reach the cluster.

* **Test 2 (Multiple-choice — 10 pts)**:
  * **Question**: *Goal 2 — In which Kubernetes namespace must the `ReferenceGrant` be created to permit an `HTTPRoute` in namespace `staging-rag` to route to `Service/vector-svc` in namespace `rag-shared`?*
  * **Answer Key / Correct Value**: Index `1` (`In rag-shared (the target Service's namespace)`)
  * **Hints**:
    - **Hint 1** (-2 pts): Think about Kubernetes ownership: who should have authority to grant permission to access a Service in `rag-shared`?
    - **Hint 2** (-3 pts): A `ReferenceGrant` always lives in the *target* (`to`) namespace (`rag-shared`), explicitly naming `from` (`staging-rag`, `HTTPRoute`) and `to` (`Service/vector-svc`).
  * **Explanation**: Placing the `ReferenceGrant` in the target namespace (`rag-shared`) ensures target owners explicitly approve cross-namespace references.

* **Test 3 (Free-response — 10 pts)**:
  * **Question**: *Goal 3 — Which `HTTPRoute` status condition transitions from `False` (`RefNotPermitted`) to `True` once the `ReferenceGrant` is applied in `rag-shared`?*
  * **Accepted Keywords** (`min_keywords: 1`): `ResolvedRefs`
  * **Hints**:
    - **Hint 1** (-2 pts): Inspect `kubectl describe httproute` before and after creating the `ReferenceGrant` and look at the condition alongside `Accepted`.
    - **Hint 2** (-3 pts): Look for the `ResolvedRefs` condition under `status.parents[].conditions[]`.
  * **Explanation**: `ResolvedRefs` validates that all `backendRefs` exist and are permitted across namespaces via `ReferenceGrant`.

* **Outcome Verification Check (`:::validation` — 0 pts)**:
  * **Title**: *Check Your Work — GitOps Policy Guardrails*
  * **Checks**:
    1. `/verify/t08/policy-negative-fixtures` (`200`): All negative test fixtures fail the repository policy-as-code validation suite.
    2. `/verify/t08/policy-remediated-pass` (`200`): Remediated PR #418 manifests pass 100% of policy checks.
    3. `/verify/t08/gitops-httproute-reconciled` (`200`): Applied `HTTPRoute` reports `Accepted=True` and `ResolvedRefs=True` and returns HTTP `200`.

---

### Ticket 09: AI-Aware Traffic Routing & Streaming Optimization with NGINX Gateway Fabric (30 pts)

> **Persona**: AI Engineer

* **Test 1 (Checklist — 10 pts)**:
  * **Question**: *Goal 1 — Which two NGINX / NGF proxy behaviors must be adjusted on `/api/v1/stream` so LLM SSE tokens stream immediately and survive 65+ second generations? (Select 2)*
  * **Answer Key / Correct Values**: Indices `[0, 1]`
    - `Disable upstream response buffering (proxy_buffering off / NGF streaming proxy setting) so tokens flush immediately`
    - `Extend the upstream read timeout past the default 60s window`
  * **Hints**:
    - **Hint 1** (-2 pts): Think about why tokens appear all at once (buffering) and why long reasoning outputs terminate at exactly 60 seconds (timeout).
    - **Hint 2** (-3 pts): Check NGF `ProxySettingsPolicy` (or `SnippetsFilter` / `UpstreamSettingsPolicy`) for response buffering and `readTimeout` settings attached to the streaming route.
  * **Explanation**: Disabling response buffering delivers tokens immediately (low TTFT), and extending read timeouts prevents 504 errors on long generations.

* **Test 2 (Free-response — 10 pts)**:
  * **Question**: *Goal 2 — Which Kubernetes Gateway API Inference Extension `backendRef` kind (paired with NGF's `endpoint-picker-shim` and Endpoint Picker) replaces a plain `Service` so `/v1/completions` routes using prompt prefix cache, queue depth, and KV-cache metrics?*
  * **Accepted Keywords** (`min_keywords: 1`): `InferencePool`
  * **Hints**:
    - **Hint 1** (-2 pts): Check the GAIE `inference.networking.k8s.io/v1` resource kind referenced in `HTTPRoute.spec.rules[].backendRefs[]`.
    - **Hint 2** (-3 pts): Target `kind: InferencePool` (`group: inference.networking.k8s.io`, `name: vllm-qwen3-32b`) instead of a plain `Service`.
  * **Explanation**: Pointing an `HTTPRoute` at an `InferencePool` lets NGF query the Endpoint Picker (EPP) over gRPC (`endpoint-picker-shim`) to stick shared prompt prefixes and route around overloaded pods.

* **Test 3 (Multiple-choice — 10 pts)**:
  * **Question**: *Goal 3 — Which NGF policy CRD tunes persistent upstream connection pooling (`keepalive`) between NGINX data-plane pods and backend LLM services?*
  * **Answer Key / Correct Value**: Index `1` (`UpstreamSettingsPolicy`)
  * **Hints**:
    - **Hint 1** (-2 pts): Differentiate NGF policies that control client-to-NGF settings from policies that control NGF-to-backend Service settings.
    - **Hint 2** (-3 pts): Look at `UpstreamSettingsPolicy` targeting the LLM backend `Service` to configure keepalive connection reuse.
  * **Explanation**: `UpstreamSettingsPolicy` configures upstream connection reuse (`keepalive`), reducing handshake overhead and improving TTFT under concurrent load.

* **Outcome Verification Check (`:::validation` — 0 pts)**:
  * **Title**: *Check Your Work — AI Streaming & Inference-Aware Routing*
  * **Checks**:
    1. `/verify/t09/sse-stream-unbuffered` (`200`): SSE stream at `/api/v1/stream` delivers TTFT < 2s and completes past 65s without `504`.
    2. `/verify/t09/inferencepool-prefix-hotpod` (`200`): Shared-prefix prompts stick to one `X-Inference-Pod` and overloaded hot pod receives 0 requests via `InferencePool`.
    3. `/verify/t09/ngf-ai-policies-accepted` (`200`): `InferencePool`, `ProxySettingsPolicy`, and `UpstreamSettingsPolicy` report `Accepted=True` under concurrency.

---

### Ticket 10: Hardening AI Inference Endpoints Against Oversized Prompts & Token Exhaustion (30 pts)

> **Persona**: AI Engineer

* **Test 1 (Multiple-choice — 10 pts)**:
  * **Question**: *Goal 1 — Which NGF policy resource rejects oversized 2 MB prompt payloads with `413 Payload Too Large` at the NGINX proxy layer before touching the Endpoint Picker or GPU pods?*
  * **Answer Key / Correct Value**: Index `1` (`ClientSettingsPolicy (body.maxSize)`)
  * **Hints**:
    - **Hint 1** (-2 pts): Think about which NGF policy governs client-to-proxy request limits such as maximum request body size.
    - **Hint 2** (-3 pts): Use `ClientSettingsPolicy` with `spec.body.maxSize` (e.g. `128k`) attached to the inference `Gateway` or `HTTPRoute`.
  * **Explanation**: `ClientSettingsPolicy` enforces `client_max_body_size` inside NGINX so oversized payloads return `413` before hitting `endpoint-picker-shim`, the EPP, or GPU workers.

* **Test 2 (Free-response — 10 pts)**:
  * **Question**: *Goal 2 — Alongside route-scoped `RateLimitPolicy`, which GAIE resource kind defines `premium` (`priority: 10`) vs. sheddable `batch` (`priority: -10`) traffic, and which `InferencePool` `failureMode` enforces dropping sheddable requests instead of falling back to round-robin?*
  * **Accepted Keywords** (`min_keywords: 2`): `InferenceObjective`, `FailClose`
  * **Hints**:
    - **Hint 1** (-2 pts): Check the GAIE CRD targeted by the `x-gateway-inference-objective` header, and compare `FailOpen` vs. `FailClose` under `InferencePool.spec.endpointPickerRef`.
    - **Hint 2** (-3 pts): Create `InferenceObjective` resources for `premium` (`10`) and `batch` (`-10`), and set `failureMode: FailClose` on the `InferencePool` so NGINX does not fall back to `random two least_conn`.
  * **Explanation**: `InferenceObjective` assigns priority so the EPP sheds negative-priority `batch` requests during saturation, and `failureMode: FailClose` stops NGINX from falling back to its default pool upstream.

* **Test 3 (Checklist — 10 pts)**:
  * **Question**: *Goal 3 — Which two actions verify that `/v1/models/internal` is properly protected and oversized prompts never reach the GPU pod? (Select 2)*
  * **Answer Key / Correct Values**: Indices `[0, 1]`
    - `External curl to /v1/models/internal returns 403 or 404`
    - `Backend LLM pod logs show zero entries when a 2 MB payload triggers 413 at NGF`
  * **Hints**:
    - **Hint 1** (-2 pts): Verify both the external HTTP response code and the absence of backend pod processing for blocked/oversized requests.
    - **Hint 2** (-3 pts): Confirm `/v1/models/internal` returns `403`/`404` externally and check `kubectl logs` on the LLM pod after sending the 2 MB `413` test.
  * **Explanation**: True edge/fabric enforcement blocks internal paths externally and rejects oversized payloads at NGF before the LLM pod logs a request.

* **Outcome Verification Check (`:::validation` — 0 pts)**:
  * **Title**: *Check Your Work — AI Inference Hardening & Load Shedding*
  * **Checks**:
    1. `/verify/t10/ai-valid-200-oversized-413` (`200`): Valid 2 KB prompt returns HTTP `200` and 2 MB payload returns HTTP `413` with zero model pod log entries.
    2. `/verify/t10/ai-ratelimit-and-load-shedding` (`200`): Burst requests trigger `429` via `RateLimitPolicy` and saturated pool drops `batch` `InferenceObjective` (`FailClose`) while `premium` returns `200`.
    3. `/verify/t10/ai-internal-models-blocked` (`200`): External curl to `/v1/models/internal` returns `403` or `404`.
