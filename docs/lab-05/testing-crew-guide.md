# Lab 5 Testing Crew Guide — Scenario Setup & Expected Outcomes

**Lab:** AppWorld FY27 — Lab 5: *Beyond Ingress: Kubernetes Traffic with Gateway API, BIG-IP CIS, and NGINX Gateway Fabric* (`beyond-ingress-gateway-api`)  
**Source of Truth:** [`lab-05-beyond-ingress-gateway-api-draft/`](../../lab-05-beyond-ingress-gateway-api-draft/) and [`infrastructure-test.md`](../../infrastructure-test.md)  
**Audience:** Lab Testers & Lab Assistants validating the 90-minute hands-on execution, lab environment state, and portal checks.

---

## 1. How the Lab Environment & Portal Work

### Three-Plane Topology
To run Scenarios `01`–`10` end-to-end, the lab uses a three-plane topology documented in [`infrastructure-test.md`](../../infrastructure-test.md):

1. **Perimeter Plane — F5 BIG-IP VE:** Manages external VIP `10.1.10.50` (`rag.appworld.example`) declaratively via AS3 (`v3.18+`) in partition `k8s`, plus `/Common/Proxy_Protocol_iRule` (and optional `/Common/gatewaylink_irule`).
2. **In-Cluster Plane — Kubernetes (`v1.30–v1.32`):**
   - **F5 BIG-IP CIS (`f5-bigip-ctlr`, `cis-system`):** Runs with `--custom-resource-mode=true`, watching `VirtualServer`, `TLSProfile`, and `IngressLink`.
   - **Legacy NGINX Ingress Controller (`nic`, `nginx-ingress`):** Serves legacy `Ingress` resources in `rag-app` and `legacy-web` for Scenarios `01`–`02` (`ingressClassName: nginx-legacy`, `/nginx-ready` on port `8081`).
   - **NGINX Gateway Fabric (`ngf`, `nginx-gateway`):** Starts on unpatched `v2.8.0` (`replicaCount: 1`) with `externalLoadBalancer.enable=true`, `snippets.enable=true`, `gwAPIExperimentalFeatures.enable=true`, and `gwAPIInferenceExtension.enable=true`.
   - **Workloads & Namespaces:** `rag-app` (labeled `gateway-access: approved`), `legacy-web`, `untrusted-dev` (unlabeled), `staging-rag` (labeled `gateway-access: approved`), and `rag-shared` (`vector-svc`), plus GAIE `InferencePool` (`vllm-qwen3-32b` + `llm-d-inference-sim:v0.8.2` ×3 + `hot` pod + `EPP`).
3. **Lab Runner / Jump Host:** Provides `kubectl`, `helm`, `curl`, `openssl`, GitOps policy-as-code workspace (`~/gitops-gateway-guardrails/`), CVE/load probe scripts, and the `f5-aw-lab-framework` web portal.

### Portal Scoring & Verification Rules (Crucial for Testers)
- **Scoring (`lab.yaml` & `tickets/ANSWER_KEY.md`):**
  - **10 core tickets × 30 pts = 300 pts**, plus **+10 completion bonus** = **310 max points**.
  - Each ticket has **3 scored `:::test` questions** (10 pts each): **10 pts** (no hints), **8 pts** (Hint 1, `-2`), **5 pts** (Hint 2, `-3`, cumulative `-5`).
  - Wrong answers cost **0 pts** (unlimited retries until first pass). Once passed or skipped (`0` pts), the step locks.
- **`:::validation` Blocks Are Informational (`0` pts):**
  - [`lab.yaml`](../../lab-05-beyond-ingress-gateway-api-draft/lab.yaml) sets `provider.type: none`. That means the **Check Your Work** (`:::validation`) checklist at the bottom of each ticket does **not** run live automated probes against BIG-IP or Kubernetes unless a live `bigip` provider is configured.
  - **Tester requirement:** Testers must validate both (a) the **portal `:::test` questions/hints/explanations** and (b) the **live Kubernetes / BIG-IP / `curl` outcomes** manually for each scenario.

### Pre-Test Alignment Notes & Known Gotchas
Before starting a test pass, verify these items so you do not hit false failures:

1. **Variable Mismatch (`dev-context.yaml` vs `infrastructure-test.md`):**
   - [`dev-context.yaml`](../../lab-05-beyond-ingress-gateway-api-draft/dev-context.yaml) currently lists `bigip_host: "10.1.1.5"` and `bigip_vip: "10.1.2.20.50"` (malformed IP string), whereas [`infrastructure-test.md`](../../infrastructure-test.md) uses `10.1.1.4` and `10.1.10.50`. Confirm the actual UDF/testbed BIG-IP IPs before running `curl` checks.
2. **Active Tickets vs. Older `docs/lab-05/*_mk2.md` Text:**
   - [`beyond_ingress_syllabus_and_toc_mk2.md`](beyond_ingress_syllabus_and_toc_mk2.md) and [`beyond_ingress_lab_content_mk2.md`](beyond_ingress_lab_content_mk2.md) still mention `llm-fast` / `llm-pro` and `100` max points in places. The **active tickets** in [`lab-05-beyond-ingress-gateway-api-draft/tickets/`](../../lab-05-beyond-ingress-gateway-api-draft/tickets/) use **GAIE `InferencePool` (`vllm-qwen3-32b` + `EPP`) and `InferenceObjective` (`premium` / `batch`)** for Scenarios `09`–`10`, and **310 max points**. Always test against the active tickets and [`tickets/ANSWER_KEY.md`](../../lab-05-beyond-ingress-gateway-api-draft/tickets/ANSWER_KEY.md).
3. **Sequential State Dependency:**
   - Tickets `01`–`10` build progressively on the same cluster/BIG-IP environment. If testing a single ticket out of order, ensure all prior target-state prerequisites listed in that ticket's **Pre-Scenario Setup** are in place.
4. **One VIP Owner in CIS:**
   - Ticket `01` uses a CIS `VirtualServer` (`rag-legacy-vs`) on VIP `10.1.10.50`. Ticket `03` replaces it with NGF GatewayLink (`ExternalLoadBalancer` / `IngressLink`) on the **same VIP**. `rag-legacy-vs` **must be deleted/retired** when activating GatewayLink, or CIS will report duplicate VIP ownership.
5. **Client IP Preservation Chain:**
   - Tickets `07` and `10` depend on Ticket `03` having **both** `/Common/Proxy_Protocol_iRule` on BIG-IP **and** `NginxProxy.spec.rewriteClientIP.mode: ProxyProtocol` in NGF. Otherwise `$binary_remote_addr` rate limits bucket every client under BIG-IP's single SNAT IP.

---

## 2. Quick Progression Matrix (All 10 Core Scenarios)

| # | Slug & Persona | Time | Starting / Broken State | Target State Left Behind for Next Ticket |
|---|---|---|---|---|
| **01** | `01-cis-ingress-sprawl` *(Network)* | 9m | Conflicting `Ingress` in `rag-app` & `legacy-web`; broken CIS `VirtualServer` (wrong `servicePort`/monitor/`poolMemberType`, no TLS redirect) | Clean `rag-app` `Ingress`; healthy `rag-legacy-vs` + `TLSProfile` (`httpTraffic: redirect`) returning HTTPS `200` |
| **02** | `02-gateway-api-ownership` *(DevOps)* | 9m | Legacy `rag-web` `Ingress` still active; no NGF `Gateway`; `untrusted-dev` namespace unlabeled | `Gateway/rag-gateway` (`nginx-gateway`, `Programmed=True`, `gateway-access: approved` selector); `rag-web` `HTTPRoute` live; legacy `rag-web` `Ingress` deleted; `untrusted-dev` route rejected (`NotAllowedByListeners`) |
| **03** | `03-cis-ngf-gatewaylink` *(Network)* | 9m | BIG-IP VIP still points to NIC (`rag-legacy-vs`); NGF lacks `NginxProxy` `ProxyProtocol` & `ExternalLoadBalancer` | `rag-legacy-vs` retired; `NginxProxy` (`ProxyProtocol` + `/nginx-ready`) + `ExternalLoadBalancer/rag-gateway-elb` (`Ready`); `/rag/whoami` echoes original `Host` & client IP |
| **04** | `04-gateway-api-canary` *(DevOps)* | 9m | `rag-api` routes all `/api/v1/query` traffic to `rag-api-v1` (or unsplit); `rag-api-v2` healthy | `HTTPRoute/rag-api` with Rule 1 (`X-Canary: true` -> `rag-api-v2` + `ResponseHeaderModifier: X-Route-Policy: canary`) & Rule 2 (90/10 `v1`/`v2`); BIG-IP CIS untouched |
| **05** | `05-zero-trust-end-to-end-tls` *(SecOps)* | 9m | `/admin/reindex` exposed externally; BIG-IP -> NGF plaintext; NGF -> `rag-backend` unverified TLS | `/admin/reindex` removed from external `HTTPRoute` (internal-only); BIG-IP -> NGF `serverSSLs` re-encrypts to NGF HTTPS listener; `BackendTLSPolicy` (`Accepted=True`) validates `rag-backend-ca` |
| **06** | `06-post-mythos-cve-patching` *(DevSecOps)* | 9m | NGF running unpatched `v2.8.0` (`replicaCount: 1`, no PDB, drain < 5s monitor interval) | NGF upgraded in-place to patched release (`v2.9.1+`), `replicas >= 2`, `PodDisruptionBudget`, drain > 5s, `0` 5xx drops under load, CVE probe blocked |
| **07** | `07-scraper-burst-mitigation` *(SecOps)* | 8m | `User-Agent: rag-scraper/1.0` & unthrottled bursts saturate `/api/v1/query` | `SnippetsFilter` (`block-rag-scraper` -> `403`) + route-scoped `RateLimitPolicy` (`rag-api-ratelimit` keyed on `$binary_remote_addr` -> `429`) on `rag-api` only (`/rag/` stays `200`) |
| **08** | `08-gitops-policy-guardrails` *(DevSecOps)* | 8m | Broken PR `#418` (`hostnames: ["*"]`, wrong `gatewayClassName`, unencrypted listener override, cross-ns `rag-shared/vector-svc` with no `ReferenceGrant`) | PR `#418` remediated; `ReferenceGrant` created in `rag-shared`; negative fixtures fail policy suite; PR passes & `HTTPRoute` reports `Accepted=True`, `ResolvedRefs=True` (`200`) |
| **09** | `09-ngf-ai-routing-streaming` *(AI)* | 10m | `/api/v1/stream` buffers & hits `504` at 60s; `/v1/completions` hits plain `Service` (`random two least_conn`) hitting `hot` pod; no keepalive pooling | `ProxySettingsPolicy` disables buffering & sets `read: 120s` (TTFT < 2s, >65s); `/v1/completions` targets `InferencePool/vllm-qwen3-32b` (EPP); `UpstreamSettingsPolicy` sets `keepAlive` (`32`); optional `/rr` baseline on separate prefix |
| **10** | `10-ai-inference-hardening` *(AI)* | 10m | No prompt size cap (`2 MB` hits pods); `InferencePool` `FailOpen` lets `batch` flood `premium`; `/v1/models/internal` reachable externally | `ClientSettingsPolicy` (`maxSize: 128k` -> `413`); `RateLimitPolicy` (`429`) + `InferenceObjective` (`premium: 10`, `batch: -10`) + `InferencePool` `failureMode: FailClose`; `/v1/models/internal` blocked (`403`/`404`) |

---

## 3. Detailed Scenario-by-Scenario Setup & Expectations

### Ticket 01: Untangling Ingress Sprawl at the BIG-IP CIS Edge
- **File:** [`01-untangling-ingress-sprawl.md`](../../lab-05-beyond-ingress-gateway-api-draft/tickets/01-cis-ingress-sprawl/01-untangling-ingress-sprawl.md) | **Persona:** Network Engineer | **Est. Time:** 9 min | **Points:** 30

#### Pre-Scenario Setup (What Must Be Seeded)
- **BIG-IP VE (`10.1.1.4`)** with AS3 `>= 3.18`, partition `k8s`, and edge cert Secret `rag-edge-tls` (`rag.appworld.example`).
- **CIS (`cis-system`)** running `--custom-resource-mode=true` (with `pool_member_type` matching cluster networking, or intentionally misaligned in the starting `VirtualServer` if testing CRD-level `poolMemberType` fix).
- **Legacy NIC (`nginx-ingress`)** running with `ingressClassName: nginx-legacy` and `/nginx-ready` exposed on port `8081`.
- **Intentionally broken state:**
  1. Overlapping `Ingress` objects in `rag-app` **and** `legacy-web` both claiming `host: rag.appworld.example`.
  2. Broken CIS `VirtualServer` (`rag-legacy-vs` on VIP `10.1.10.50`) with wrong `servicePort`, mismatched health monitor probe path/protocol (causing `503`), and missing `tlsProfileName` / `httpTraffic: redirect`.

#### What the Student Must Do (Expected End State)
1. **Goal 1 — Eliminate Ingress Conflicts:** Delete or remove the competing host/path rule from the `Ingress` in `legacy-web` so `rag-app` cleanly owns `rag.appworld.example`.
2. **Goal 2 — Restore CIS Pool Health:** Inspect CIS logs (`kubectl logs -n cis-system ...`) and fix `VirtualServer/rag-legacy-vs` `servicePort` (`80` on `nic-nginx-ingress-controller`), `monitor` (`GET /nginx-ready` returning `200`), and `poolMemberType` alignment so BIG-IP pool members go green.
3. **Goal 3 — Enforce Edge TLS & Redirect:** Attach `TLSProfile/rag-edge-tlsprofile` (`termination: edge`, `clientSSL: rag-edge-tls`) and set `httpTraffic: redirect` on `VirtualServer/rag-legacy-vs`.

#### Tester Verification & Expected Outcomes
- `kubectl get ingress -A -o wide`: Only `rag-app` claims `rag.appworld.example` (no `legacy-web` conflict).
- `kubectl get vs -n rag-app` / BIG-IP TMUI: `rag-legacy-vs` reports `Status: Ok`, pool members green.
- **HTTPS probe (20×):** `for i in {1..20}; do curl -sk -o /dev/null -w "%{http_code}\n" --resolve rag.appworld.example:443:10.1.10.50 https://rag.appworld.example/rag/health; done` → all `200`.
- **HTTP redirect probe:** `curl -i http://10.1.10.50/rag/health -H "Host: rag.appworld.example"` → `301`/`302`/`308` redirecting to `https://`.
- **Portal Answer Key:** Q1 `legacy-web` / `ingress` (Free-resp); Q2 Options `0, 1, 2` (Checklist); Q3 `tls.httpTraffic: redirect` (MC).

---

### Ticket 02: Separating Platform Ownership from App Routing with Gateway API & NGF
- **File:** [`01-gateway-api-ownership.md`](../../lab-05-beyond-ingress-gateway-api-draft/tickets/02-gateway-api-ownership/01-gateway-api-ownership.md) | **Persona:** DevOps Engineer | **Est. Time:** 9 min | **Points:** 30

#### Pre-Scenario Setup (What Must Be Seeded)
- Ticket `01` complete (healthy `rag-web` behind legacy `Ingress`).
- **Gateway API Experimental CRDs** + **NGF (`v2.8.0`)** installed in `nginx-gateway` (`gatewayClassName: nginx`).
- **Namespaces:** `rag-app` labeled `gateway-access: "approved"`; `untrusted-dev` created **without** the `gateway-access` label.
- **TLS Secret:** `rag-edge-tls` present in `nginx-gateway` (and/or `rag-app` as configured).
- **Test/rogue manifest or instructions:** A sample `HTTPRoute` in `untrusted-dev` targeting `rag-gateway` (either pre-seeded or applied by the student to prove rejection).

#### What the Student Must Do (Expected End State)
1. **Goal 1 — Enforce Gateway Attachment Boundaries:** Deploy `Gateway/rag-gateway` in `nginx-gateway` (`gatewayClassName: nginx`) with HTTPS listener (`port: 443`, `hostname: rag.appworld.example`, `certificateRefs: rag-edge-tls`) and `allowedRoutes.namespaces.from: Selector` matching `gateway-access: "approved"`.
2. **Goal 2 — Migrate `rag-web` to `HTTPRoute`:** Deploy `HTTPRoute/rag-web` in `rag-app` referencing `rag-gateway` (`namespace: nginx-gateway`), verify `Accepted=True`, `ResolvedRefs=True`, and HTTP `200`, **then** delete the legacy `rag-web` `Ingress`.
3. **Goal 3 — Prove Multi-Tenant Governance:** Verify an `HTTPRoute` in `untrusted-dev` targeting `rag-gateway` is rejected with `Accepted: False` and `Reason: NotAllowedByListeners`.

#### Tester Verification & Expected Outcomes
- `kubectl get gateway -n nginx-gateway rag-gateway -o yaml`: `Accepted=True`, `Programmed=True`.
- `kubectl get ingress -n rag-app`: Legacy `rag-web` `Ingress` is gone.
- `kubectl describe httproute -n rag-app rag-web`: `Accepted=True`, `ResolvedRefs=True`; testing through NGF returns HTTP `200` for `/rag/`.
- `kubectl describe httproute -n untrusted-dev <route>`: `Accepted=False`, `Reason: NotAllowedByListeners`.
- **Portal Answer Key:** Q1 Option `2` (`from: Selector with matchLabels`, MC); Q2 `[1, 3, 2, 0]` (Ordering); Q3 `NotAllowedByListeners` (Free-resp).

---

### Ticket 03: Bridging BIG-IP CIS and NGINX Gateway Fabric with GatewayLink
- **File:** [`01-bridging-cis-and-ngf.md`](../../lab-05-beyond-ingress-gateway-api-draft/tickets/03-cis-ngf-gatewaylink/01-bridging-cis-and-ngf.md) | **Persona:** Network Engineer | **Est. Time:** 9 min | **Points:** 30

#### Pre-Scenario Setup (What Must Be Seeded)
- Ticket `02` complete (`Gateway/rag-gateway` and `HTTPRoute/rag-web` working inside cluster).
- **BIG-IP iRule:** `/Common/Proxy_Protocol_iRule` pre-created on BIG-IP (and `/Common/clientssl` profile available).
- **Starting gap:** External VIP `10.1.10.50` still routes to NIC (`VirtualServer/rag-legacy-vs`), and `NginxProxy` / `ExternalLoadBalancer` (`gatewayLink`) are not yet configured (or lack `rewriteClientIP` and `/nginx-ready` alignment).
- **Backend endpoint:** `rag-web:80` exposes `/rag/whoami` echoing `Host`, `X-Forwarded-For`, `X-Real-IP`, and `$remote_addr`.

#### What the Student Must Do (Expected End State)
1. **Goal 1 — Provision GatewayLink Integration:** Retire `VirtualServer/rag-legacy-vs` (avoiding duplicate VIP ownership!) and create `ExternalLoadBalancer/rag-gateway-elb` in `nginx-gateway` targeting `Gateway/rag-gateway` (`virtualServerAddress: "10.1.10.50"`, `partition: k8s`, `host: rag.appworld.example`, `iRules: ["/Common/Proxy_Protocol_iRule"]`, `monitors: ["/Common/http"]`). *(Note: Omit `serverSSLs` here if staging the plaintext BIG-IP → NGF baseline that Ticket `05` remediates, or align with Ticket `05` test script.)*
2. **Goal 2 — Align `NginxProxy` Probing & Client IP:** Configure `NginxProxy/ngf-proxy-config` (`nginx-gateway`) attached via `Gateway.spec.infrastructure.parametersRef` with `rewriteClientIP.mode: ProxyProtocol` (`trustedAddresses` + `setIPRecursively: true`) and readiness probe `/nginx-ready`.
3. **Goal 3 — Verify End-to-End Context Propagation:** Curl `https://10.1.10.50/rag/whoami` (`Host: rag.appworld.example`) and confirm preserved `Host` and real client IP (not BIG-IP SNAT IP).

#### Tester Verification & Expected Outcomes
- `kubectl get externalloadbalancer -n nginx-gateway`: `Ready` status; CIS created `IngressLink` targeting NGF data-plane pods (not `rag-web` pods).
- BIG-IP pool health monitor against NGF `/nginx-ready` is green.
- `curl -sk --resolve rag.appworld.example:443:10.1.10.50 https://rag.appworld.example/rag/whoami` → HTTP `200`, JSON echoes `Host: rag.appworld.example` and jump-host client IP.
- **Portal Answer Key:** Q1 Option `1` (MC); Q2 Options `0, 1` (Checklist); Q3 `Host` / `client` / `X-Forwarded-For` (Free-resp).

---

### Ticket 04: Executing a Zero-Downtime Canary Cutover with Gateway API Traffic Splitting
- **File:** [`01-canary-traffic-splitting.md`](../../lab-05-beyond-ingress-gateway-api-draft/tickets/04-gateway-api-canary/01-canary-traffic-splitting.md) | **Persona:** DevOps Engineer | **Est. Time:** 9 min | **Points:** 30

#### Pre-Scenario Setup (What Must Be Seeded)
- Ticket `03` complete (GatewayLink live on `10.1.10.50`).
- **Workloads in `rag-app`:** `rag-api-v1:80` and `rag-api-v2:80` running and serving `/api/v1/query` with `X-App-Version: v1` / `v2` (or distinct body).
- **Initial `HTTPRoute/rag-api`:** Pointing 100% to `rag-api-v1` (or unsplit baseline).

#### What the Student Must Do (Expected End State)
1. **Goal 1 — Deterministic QA Header Routing:** Add Rule 1 on `HTTPRoute/rag-api` matching `/api/v1/query` + header `X-Canary: true` pointing 100% to `rag-api-v2`.
2. **Goal 2 — Portable Weighted Canary Split:** Add Rule 2 matching `/api/v1/query` with `backendRefs` weights `90` (`rag-api-v1`) and `10` (`rag-api-v2`) — **without** touching BIG-IP CIS or `Gateway/rag-gateway`.
3. **Goal 3 — Response Header Telemetry:** Add `filters: [{ type: ResponseHeaderModifier, responseHeaderModifier: { add: [{ name: X-Route-Policy, value: canary }] } }]` to Rule 1.

#### Tester Verification & Expected Outcomes
- **Canary QA check (20×):** `curl -ski -H "X-Canary: true" ... https://rag.appworld.example/api/v1/query` → 100% `rag-api-v2` and includes `X-Route-Policy: canary`.
- **Weighted split check (100×):** Standard requests without `X-Canary` distribute ~90% `v1` / ~10% `v2` with `0` errors.
- **CIS check:** `ExternalLoadBalancer` / BIG-IP CIS objects show no change needed.
- **Portal Answer Key:** Q1 Option `0` (MC); Q2 `weight` (Free-resp); Q3 `ResponseHeaderModifier` (MC).

---

### Ticket 05: Enforcing Zero-Trust Ingress Boundaries & End-to-End TLS Across CIS and NGF
- **File:** [`01-zero-trust-and-tls.md`](../../lab-05-beyond-ingress-gateway-api-draft/tickets/05-zero-trust-end-to-end-tls/01-zero-trust-and-tls.md) | **Persona:** SecOps Engineer | **Est. Time:** 9 min | **Points:** 30

#### Pre-Scenario Setup (What Must Be Seeded)
- **Workloads in `rag-app`:**
  - `rag-backend:443` serving HTTPS (`/rag/` and `/admin/reindex` returning `200`) using Secret `rag-backend-tls` signed by lab CA.
  - `ConfigMap/rag-backend-ca` (`ca.crt`) present in `rag-app`.
- **Intentionally insecure starting state:**
  1. `/admin/reindex` is exposed on the external `HTTPRoute` attached to `rag-gateway` (reachable via `https://10.1.10.50/admin/reindex`).
  2. BIG-IP → NGF transit is plaintext HTTP (no `serverSSLs` on `ExternalLoadBalancer` / `TLSProfile` re-encrypt, or NGF listener lacks TLS).
  3. No `BackendTLSPolicy` attached to `Service/rag-backend`.

#### What the Student Must Do (Expected End State)
1. **Goal 1 — Isolate Administrative Routes:** Remove `/admin/reindex` from the external `HTTPRoute` (and optionally bind it to an internal-only `Gateway`/listener or keep cluster-internal `Service/rag-backend` access).
2. **Goal 2 — Enforce BIG-IP ↔ NGF TLS Re-Encryption:** Ensure `Gateway/rag-gateway` has an HTTPS listener (`rag-edge-tls`) and `ExternalLoadBalancer` / CIS `TLSProfile` configures `serverSSLs` (`/Common/serverssl`) so BIG-IP re-encrypts to NGF.
3. **Goal 3 — Validate Backend TLS via `BackendTLSPolicy`:** Apply `BackendTLSPolicy/rag-backend-tls-policy` in `rag-app` targeting `Service/rag-backend` with `validation.hostname: rag-backend.rag-app.svc.cluster.local` and `caCertificateRefs` pointing to `ConfigMap/rag-backend-ca`.

#### Tester Verification & Expected Outcomes
- External `curl -sk https://rag.appworld.example/admin/reindex` → `403` or `404`; internal cluster pod curl to `https://rag-backend.rag-app.svc.cluster.local/admin/reindex` → `200`.
- BIG-IP pool / `ExternalLoadBalancer` uses `serverSSLs` toward NGF HTTPS listener.
- `kubectl get backendtlspolicy -n rag-app` → `Accepted=True`; external `GET /rag/` → `200`.
- **Portal Answer Key:** Q1 Option `1` (MC); Q2 Options `0, 1` (Checklist); Q3 `BackendTLSPolicy` (Free-resp).

---

### Ticket 06: Rapid Post-Mythos CVE Remediation — Upgrading NGINX & NGF with Zero Dropped Requests
- **File:** [`01-post-mythos-cve-upgrade.md`](../../lab-05-beyond-ingress-gateway-api-draft/tickets/06-post-mythos-cve-patching/01-post-mythos-cve-upgrade.md) | **Persona:** DevSecOps Engineer | **Est. Time:** 9 min | **Points:** 30

#### Pre-Scenario Setup (What Must Be Seeded)
- **K8s Cluster:** Must have **2+ worker nodes** (or schedulable topology) so `replicas >= 2` and a `PodDisruptionBudget` (`minAvailable: 1`) function cleanly.
- **Unpatched baseline:** NGF deployed at pre-patch release (e.g., `v2.8.0`) with `replicaCount: 1`, **no** `PodDisruptionBudget`, and default termination grace / `preStop` shorter than BIG-IP's 5s `/nginx-ready` probe interval.
- **Jump Host assets:**
  - Reachable/cached patched NGF chart & images (e.g., `v2.9.1`).
  - Continuous synthetic `curl` loop script against `https://10.1.10.50/rag/health` logging HTTP codes.
  - Simulated malformed HTTP/2 / header CVE probe script (fails/triggers on unpatched `v2.8.0`, passes/mitigated on `v2.9.1`).

#### What the Student Must Do (Expected End State)
1. **Goal 1 — Audit Vulnerable Images:** Inventory all pods/containers in `nginx-gateway` (`kubectl get pods -n nginx-gateway -o jsonpath='{.items[*].spec.containers[*].image}'`).
2. **Goal 2 — Harden Drain & HA Prerequisites:** Scale NGF/data-plane to `replicas >= 2`, create/verify a `PodDisruptionBudget`, and set `terminationGracePeriodSeconds` / `preStop` sleep longer than BIG-IP's 5s `/nginx-ready` probe interval **before** upgrading.
3. **Goal 3 — Execute Zero-Downtime Rolling Patch:** Start continuous `curl` load, run `helm upgrade` to the patched NGF release (`v2.9.1`), verify 100% patched image tags, `0` 5xx drops, and mitigated CVE probe.

#### Tester Verification & Expected Outcomes
- `kubectl get pods -n nginx-gateway -o jsonpath='{.items[*].spec.containers[*].image}'` → 100% patched tags.
- `kubectl get deploy,pdb -n nginx-gateway` → `replicas >= 2`, active PDB.
- Synthetic `curl` log during entire `helm upgrade` → **0 non-200 / 5xx responses**; CVE probe script reports mitigated.
- **Portal Answer Key:** Q1 `nginx-gateway` / `image` (Free-resp); Q2 `[3, 1, 0, 2]` (Ordering); Q3 Option `0` (MC).

---

### Ticket 07: Mitigating Automated Scrapers & Burst Abuse Across BIG-IP CIS and NGF
- **File:** [`01-scraper-and-rate-limiting.md`](../../lab-05-beyond-ingress-gateway-api-draft/tickets/07-scraper-burst-mitigation/01-scraper-and-rate-limiting.md) | **Persona:** SecOps Engineer | **Est. Time:** 8 min | **Points:** 30

#### Pre-Scenario Setup (What Must Be Seeded)
- Ticket `03` (`Proxy_Protocol_iRule` + `NginxProxy.spec.rewriteClientIP`) and Ticket `04` (`HTTPRoute/rag-api`) active.
- **NGF Helm flag:** `snippets.enable=true` must be enabled in `ngf-values.yaml`.
- **Starting gap:** No `SnippetsFilter` blocking `rag-scraper/1.0`, and no `RateLimitPolicy` on `rag-api`.

#### What the Student Must Do (Expected End State)
1. **Goal 1 — Block Known Scraper Signatures:** Create `SnippetsFilter/block-rag-scraper` (`http.server.location` checking `$http_user_agent ~* "rag-scraper/1\.0"` → `return 403;`) and attach it via `extensionRef` on `HTTPRoute/rag-api`.
2. **Goal 2 — Enforce Client-IP-Keyed API Rate Limiting:** Create `RateLimitPolicy/rag-api-ratelimit` targeting `HTTPRoute/rag-api` (NOT the shared `Gateway`) with `key: "$binary_remote_addr"` (e.g., `rate: 5r/s`, `burst: 5`, `rejectCode: 429`).
3. **Goal 3 — Preserve Legitimate User Experience:** Verify normal requests and `/rag/` static assets stay `200` while Client A bursts return `429` without affecting Client B.

#### Tester Verification & Expected Outcomes
- Normal browser request to `/api/v1/query` & `/rag/` → `200`.
- `curl -sk -A "rag-scraper/1.0" https://rag.appworld.example/api/v1/query` → `403`.
- Concurrent burst from Client A (30 rapid requests) → initial `200`s then `429`, while concurrent Client B (from a distinct IP / `X-Forwarded-For` test context) and `/rag/` remain `200`.
- **Tester Watchout:** If Client A & Client B run from the same Jump Host IP without distinct source IPs, `$binary_remote_addr` will see the same IP! Test Client A vs Client B from two distinct source IPs or verify `X-Forwarded-For` / client-IP preservation first.
- **Portal Answer Key:** Q1 Option `2` (`403 Forbidden`, MC); Q2 Options `0, 1` (Checklist); Q3 `429` (Free-resp).

---

### Ticket 08: Enforcing Policy-as-Code Guardrails for Gateway API & CIS Manifests
- **File:** [`01-gitops-policy-guardrails.md`](../../lab-05-beyond-ingress-gateway-api-draft/tickets/08-gitops-policy-guardrails/01-gitops-policy-guardrails.md) | **Persona:** DevSecOps Engineer | **Est. Time:** 8 min | **Points:** 30

#### Pre-Scenario Setup (What Must Be Seeded)
- **Namespaces:** `staging-rag` (labeled `gateway-access: "approved"`) and `rag-shared` (hosting `Service/vector-svc:80` returning `200`).
- **Jump Host GitOps Workspace (e.g., `~/gitops-gateway-guardrails/`):**
  - Broken PR `#418` YAML containing 4 defects: `hostnames: ["*"]`, unapproved `gatewayClassName`, unencrypted/non-compliant listener TLS override, and a cross-namespace `backendRef` to `rag-shared/vector-svc` with **no** `ReferenceGrant`.
  - `fixtures/negative/` directory containing negative test manifests.
  - Policy-as-code validation script (OPA/Conftest, Kyverno CLI, or Python validator).

#### What the Student Must Do (Expected End State)
1. **Goal 1 — Remediate Gateway API & CIS Violations:** Fix PR `#418` (explicit FQDN hostname, `gatewayClassName: nginx`, compliant TLS settings).
2. **Goal 2 — Authorize Cross-Namespace Access via `ReferenceGrant`:** Create `ReferenceGrant/allow-staging-rag-to-vector` **inside namespace `rag-shared`** (target namespace, NOT `staging-rag`) permitting `HTTPRoute` from `staging-rag` to `Service/vector-svc`.
3. **Goal 3 — Prove Policy-as-Code & Live Reconciliation:** Run the validation script (negative fixtures fail, remediated PR passes) and apply to the cluster so `HTTPRoute` transitions `ResolvedRefs` from `False` (`RefNotPermitted`) to `True` (`Accepted=True`, `ResolvedRefs=True`).

#### Tester Verification & Expected Outcomes
- Validation script: all `fixtures/negative/` fail; remediated PR `#418` passes 100%.
- `kubectl get referencegrant -n rag-shared` → exists and scopes `from: staging-rag (HTTPRoute)` to `to: Service/vector-svc`.
- `kubectl describe httproute -n staging-rag` → `Accepted=True`, `ResolvedRefs=True`; external request to route returns `200`.
- **Portal Answer Key:** Q1 Options `0, 1, 2` (Checklist); Q2 Option `1` (`In rag-shared`, MC); Q3 `ResolvedRefs` (Free-resp).

---

### Ticket 09: AI-Aware Traffic Routing & Streaming Optimization with NGINX Gateway Fabric
- **File:** [`01-ai-routing-and-streaming.md`](../../lab-05-beyond-ingress-gateway-api-draft/tickets/09-ngf-ai-routing-streaming/01-ai-routing-and-streaming.md) | **Persona:** AI Engineer | **Est. Time:** 10 min | **Points:** 30

#### Pre-Scenario Setup (What Must Be Seeded)
- **NGF Helm flags:** `gwAPIExperimentalFeatures.enable=true` and `gwAPIInferenceExtension.enable=true` (running `endpoint-picker-shim` in `nginx-gateway`).
- **GAIE `v1.5.0` CRDs** installed (`InferencePool`, `InferenceObjective`).
- **Workloads in `rag-app`:**
  - `rag-stream:80` serving `/api/v1/stream` (SSE `text/event-stream`, 1 token/sec for **70 seconds**).
  - `vllm-qwen3-32b` (`llm-d-inference-sim:v0.8.2` ×3 + 1 overloaded `hot` pod with high queue depth & 95% KV-cache) + `InferencePool/vllm-qwen3-32b` + `vllm-qwen3-32b-epp` + plain baseline `Service/vllm-qwen3-32b-rr`.
- **Starting broken state:**
  - `HTTPRoute/rag-llm-stream` has default NGINX buffering (on) & 60s read timeout (causing stalls and `504` at 60s).
  - `/v1/completions` points at plain `Service/vllm-qwen3-32b-rr` (round-robin/least_conn, hitting `hot` pod, no prefix affinity).
  - No `UpstreamSettingsPolicy` keepalive pooling.

#### What the Student Must Do (Expected End State)
1. **Goal 1 — Enable Real-Time SSE Streaming:** Attach `ProxySettingsPolicy/llm-stream-proxy-policy` to `HTTPRoute/rag-llm-stream` with `buffering.disable: true` and `timeout.read: "120s"`.
2. **Goal 2 — Enable Inference-Aware Routing (`InferencePool` + EPP):** Point `/v1/completions` on `HTTPRoute/rag-llm-inference` to `kind: InferencePool` (`group: inference.networking.k8s.io`, `name: vllm-qwen3-32b`). **Tester Watchout:** Keep any plain-`Service` A/B baseline (`vllm-qwen3-32b-rr`) on a **separate path prefix** (e.g., `/rr` with `URLRewrite`)—in NGF `v2.8.0`, mixing `Service` and `InferencePool` on the same path causes NGINX config rejection (`unknown "inference_backend_..." variable`)!
3. **Goal 3 — Tune Upstream Keepalives:** Apply `UpstreamSettingsPolicy/llm-keepalive-policy` targeting `rag-stream` / `vllm-qwen3-32b-rr` with `keepAlive.connections: 32`.

#### Tester Verification & Expected Outcomes
- `curl -sN ... https://rag.appworld.example/api/v1/stream` → first token arrives in `< 2s`, stream completes past `65s` (70s) without `504`.
- Repeated shared-prefix `POST /v1/completions` requests stick to the same `X-Inference-Pod` header and `vllm-qwen3-32b-hot` receives `0` requests.
- `kubectl get inferencepool,proxysettingspolicy,upstreamsettingspolicy -n rag-app` → `Accepted=True`.
- **Portal Answer Key:** Q1 Options `0, 1` (Checklist); Q2 `InferencePool` (Free-resp); Q3 `UpstreamSettingsPolicy` (MC).

---

### Ticket 10: Hardening AI Inference Endpoints Against Oversized Prompts & Token Exhaustion
- **File:** [`01-hardening-ai-inference.md`](../../lab-05-beyond-ingress-gateway-api-draft/tickets/10-ai-inference-hardening/01-hardening-ai-inference.md) | **Persona:** AI Engineer | **Est. Time:** 10 min | **Points:** 30

#### Pre-Scenario Setup (What Must Be Seeded)
- Ticket `09` complete (`HTTPRoute/rag-llm-inference`, `InferencePool/vllm-qwen3-32b`, `4.sim-hot-pod.yaml` still running to generate saturation).
- **Workload endpoint:** `/v1/models/internal` returning `200` internally and currently reachable externally (or exposed on an `HTTPRoute`).
- **Starting unhardened state:**
  - No `ClientSettingsPolicy` (2 MB prompts reach EPP/model pods).
  - No `RateLimitPolicy` on `rag-llm-inference`.
  - No `InferenceObjective` (`premium` / `batch`), and `InferencePool` `failureMode` is `FailOpen` (default, falling back to `random two least_conn`).

#### What the Student Must Do (Expected End State)
1. **Goal 1 — Reject Oversized Payloads at NGF:** Attach `ClientSettingsPolicy/llm-payload-limit` to `HTTPRoute/rag-llm-inference` with `body.maxSize: "128k"`.
2. **Goal 2 — Enforce Tiered Rate Limits & Priority Load Shedding:**
   - Attach `RateLimitPolicy/llm-inference-ratelimit` to `HTTPRoute/rag-llm-inference` (`rate: 2r/s`, `burst: 2`, `rejectCode: 429`).
   - Create `InferenceObjective/premium` (`priority: 10`) and `InferenceObjective/batch` (`priority: -10`) referencing `vllm-qwen3-32b`.
   - Patch `InferencePool/vllm-qwen3-32b` `endpointPickerRef.failureMode: FailClose`.
3. **Goal 3 — Lock Down Internal Model Paths:** Block external access to `/v1/models/internal` (`403` or `404` on `HTTPRoute`/policy).

#### Tester Verification & Expected Outcomes
- Valid `2 KB` prompt to `/v1/completions` → `200`; `2 MB` payload → `413` at NGF with **zero** new entries in `vllm` pod or EPP logs.
- Burst `> 2r/s` triggers `429`; under pool saturation, requests with `x-gateway-inference-objective: batch` are dropped while `x-gateway-inference-objective: premium` returns `200`.
- `curl -sk https://rag.appworld.example/v1/models/internal` → `403` or `404`.
- **Portal Answer Key:** Q1 Option `1` (`ClientSettingsPolicy (body.maxSize)`, MC); Q2 `InferenceObjective`, `FailClose` (`min_keywords: 2`, Free-resp); Q3 Options `0, 1` (Checklist).

---

## 4. Optional & In-Progress Tracks (Out of Core Baseline)

These directories sit outside `tickets/` so `labctl validate` passes cleanly on the 10-ticket baseline:

### A. Supplemental F5 WAF for NGINX Track (`6a`, `7a`, `8a`, `10a`)
- **Location:** [`lab-05-beyond-ingress-gateway-api-draft/supplemental-tickets/`](../../lab-05-beyond-ingress-gateway-api-draft/supplemental-tickets/) (see [`README.md`](../../lab-05-beyond-ingress-gateway-api-draft/supplemental-tickets/README.md) and [`ANSWER_KEY.md`](../../lab-05-beyond-ingress-gateway-api-draft/supplemental-tickets/ANSWER_KEY.md)).
- **Extra Setup Required:** NGINX Plus + App Protect data-plane image (`app-protect-module-plus`), `NginxProxy.spec.waf.enable: true` (spawning `waf-enforcer` and `waf-config-mgr` sidecars), and an HTTP/HTTPS/NIM/PLM server hosting pre-compiled `.tgz` WAF policy bundles.
- **How They Map to Core Scenarios:**
  - `6a` (replaces `06`): Adds emergency `WAFPolicy` `.tgz` virtual patch (`403`) + multi-container rolling upgrade (`waf-enforcer`, `waf-config-mgr`, NGINX Plus).
  - `7a` (replaces `07`): Replaces `SnippetsFilter` with declarative `WAFPolicy` (`403` on scrapers & SQLi/XSS) + `RateLimitPolicy` (`429`).
  - `8a` (replaces `08`): Adds GitOps guardrails (PR `#419`) blocking `transparent` / unapproved `WAFPolicy` overrides (due to Gateway API inherited attachment).
  - `10a` (replaces `10`): Layers AI/JSON-tuned `WAFPolicy` (`403`) on `/api/v1/chat` with `ClientSettingsPolicy` (`413`) and `RateLimitPolicy` (`429`), while keeping benign technical prompts `200` and `/api/v1/stream` unbuffered. *(Note: `10a` references `/api/v1/chat`, `llm-fast`, and `llm-pro` alongside `vllm-sim`.)*

### B. Working / Ideation Ticket (`11-gaie-epp-deep-dive`)
- **Location:** [`lab-05-beyond-ingress-gateway-api-draft/working-tickets/11-gaie-epp-deep-dive/`](../../lab-05-beyond-ingress-gateway-api-draft/working-tickets/11-gaie-epp-deep-dive/01-gaie-epp-tuning-and-rollout.md).
- **Status:** Experimental / WIP (not part of the 10-ticket AppWorld delivery). Tests restoring `metrics-data-source` + `core-metrics-extractor` + `2/2/3` scorer weights on `EndpointPickerConfig`, binding `ClusterRole/system:auth-delegator` for authenticated `:9090/metrics` scraping, and an 80/20 canary split across two `InferencePool`s (`vllm-qwen3-32b` and `vllm-qwen3-32b-v2`).
