# Lab Syllabus & Table of Contents
## Beyond Ingress: Kubernetes Traffic with Gateway API, BIG-IP CIS, and NGINX Gateway Fabric

**AppWorld FY27 Academy Lab (#5)**  
**Products Covered:** F5 BIG-IP Container Ingress Services (CIS), NGINX Gateway Fabric (NGF), NGINX  
**SEM Sponsor:** Chris Nelson  
**PM Sponsor:** TBD  
**Lab Developers:** Micheal Kingston, Gage Kulland, Jasen Stoeker, Gregg Marxer  
**Lab Presenter:** Gage Kulland  
**Lab Testers:** Carl Brothers, Marlon Clarke, Maurice Gordon, Jasen Stoeker, Gregg Marxer  
**Lab Assistants:** Maurice Gordon, Jasen Stoeker  
**Format:** Presentation and Pre-Lab (30 min) · Hands-On Execution (90 min) · 10 Multi-Goal Outcome-Based Scenarios (100 Points Max)

---

## 1. Executive Summary

Modern enterprises adopting Kubernetes face two simultaneous shifts: replacing rigid, annotation-heavy `Ingress` resources with the role-oriented **Kubernetes Gateway API**, and safely exposing **AI-powered workloads (such as RAG and LLM inference)** behind enterprise perimeter infrastructure.

This lab equips practitioners across five real-world engineering personas—**Network Engineer, DevOps Engineer, SecOps Engineer, DevSecOps Engineer, and AI Engineer**—to build, secure, patch, and optimize an end-to-end Kubernetes traffic architecture using **BIG-IP Container Ingress Services (CIS)**, **NGINX Gateway Fabric (NGF)**, and **NGINX**.

Rather than following "click-and-go" step-by-step instructions, participants are placed in realistic, multi-layered operational situations—each requiring **3 distinct, verifiable engineering goals**—with automated programmatic verification and a **two-tier Hint system** (10 pts without hints, 8 pts with Hint 1, 5 pts with Hint 2) that rewards architectural reasoning and troubleshooting.

---

## 2. Learning Goals & Measurable Outcomes

By completing this lab, participants will be able to:

1. **Articulate & Execute the Move from Ingress to Gateway API:** Diagnose the operational limits of shared `Ingress` annotations and implement role-separated `GatewayClass`, `Gateway`, and `HTTPRoute` resources on NGINX Gateway Fabric.
2. **Integrate Enterprise Edge with In-Cluster Fabric:** Connect external BIG-IP (via **BIG-IP CIS**) to **NGINX Gateway Fabric** using **GatewayLink (`ExternalLoadBalancer` + `NginxProxy`)**, eliminating BIG-IP pod-churn while preserving client IP and health-check accuracy.
3. **Operate Safe, Portable Traffic Management:** Execute zero-downtime canary cutovers using native Gateway API weighted traffic splitting, header matching, and response header modifiers—without touching perimeter BIG-IP configuration.
4. **Respond Rapidly in a Post-Mythos Threat Landscape:** Audit vulnerable NGINX/NGF container images, harden HA & CIS graceful-draining prerequisites, and perform zero-downtime rolling CVE upgrades.
5. **Enforce Layered Security & GitOps Guardrails:** Implement end-to-end TLS (`TLSProfile` + `BackendTLSPolicy`), zero-trust route isolation, client-IP-aware NGF `RateLimitPolicy` abuse mitigation, and policy-as-code validation (`ReferenceGrant`, host/class rules) for Gateway API manifests.
6. **Optimize & Secure AI Traffic with NGF:** Configure NGF streaming/keepalive policies (`ProxySettingsPolicy` / `UpstreamSettingsPolicy`), model-tier/AI routing (`HTTPRoute` / `InferencePool`), and prompt-payload & burst protections (`ClientSettingsPolicy` + `RateLimitPolicy`) for a live RAG application.

---

## 3. Time Management & Delivery Structure (120 Minutes Total)

| Segment | Duration | Focus & Delivery Mode |
|---|---|---|
| **Presentation and Pre-Lab** | **30 min** | Architecture briefing (Ingress vs. Gateway API, CIS + NGF GatewayLink pattern, post-Mythos patching mindset, NGF AI capabilities) + friction-free lab access verification. |
| **Phase 1: Foundation & Migration** | **18 min** | Scenarios 1–2 (6 goals): Stabilize BIG-IP CIS edge & migrate to role-separated NGF Gateway API. |
| **Phase 2: Hybrid CIS + NGF Delivery** | **18 min** | Scenarios 3–4 (6 goals): Bridge BIG-IP CIS to NGF via GatewayLink & run portable canary splits. |
| **Phase 3: Security & Post-Mythos Ops** | **34 min** | Scenarios 5–8 (12 goals): Zero-trust end-to-end TLS, zero-downtime NGINX/NGF CVE patching, client-IP-aware rate limiting, and GitOps guardrails. |
| **Phase 4: NGF AI Routing & Security** | **20 min** | Scenarios 9–10 (6 goals): Unbuffered LLM SSE streaming, model-tier routing, keepalive tuning, and AI payload/burst protection. |

---

## 4. Persona Matrix & Scenario Alignment

| Persona | Scenarios Owned | Core Responsibility in Lab |
|---|---|---|
| **Network Engineer** | Scenarios 1, 3 *(6 goals)* | Owns north-south BIG-IP CIS virtual servers, TLS redirect, health monitors, GatewayLink (`ExternalLoadBalancer`), and client-IP preservation into NGF. |
| **DevOps Engineer** | Scenarios 2, 4 *(6 goals)* | Owns cluster-level `Gateway` listener boundaries, namespace isolation (`allowedRoutes`), legacy `Ingress` retirement, and zero-downtime Gateway API canary routing. |
| **SecOps Engineer** | Scenarios 5, 7 *(6 goals)* | Owns zero-trust route separation, end-to-end TLS enforcement (`TLSProfile` + `BackendTLSPolicy`), and client-IP-aware edge/fabric scraper & burst mitigation. |
| **DevSecOps Engineer** | Scenarios 6, 8 *(6 goals)* | Owns HA/PDB readiness + rapid post-Mythos NGINX/NGF CVE rolling remediation and policy-as-code (`ReferenceGrant`, host/class) Gateway API GitOps guardrails. |
| **AI Engineer** | Scenarios 9, 10 *(6 goals)* | Owns LLM SSE streaming & keepalive optimization, `llm-fast` vs. `llm-pro` model routing, and NGF protections against oversized prompts, GPU token exhaustion, and internal model paths. |

---

## 5. Table of Contents & Lab Wireframe (All 10 Scenarios · 30 Goals Total)

### Phase 1: Legacy Baseline & The Case for Gateway API
- **[Scenario 1: Untangling Ingress Sprawl at the BIG-IP CIS Edge](beyond_ingress_lab_content_mk2.md#scenario-1-untangling-ingress-sprawl-at-the-big-ip-cis-edge)** *(Network Engineer · 10 pts)*
  - **Goals:** 
    - (1) Resolve overlapping legacy `Ingress` host/path rules across namespaces
    - (2) Align CIS `VirtualServer` `servicePort`, health monitor, and `poolMemberType` to eliminate `503`s 
    - (3) Enforce HTTPS termination (`TLSProfile`) with HTTP-to-HTTPS redirect.
  - **Verification:** 20-request HTTPS `200` probe, HTTP `301`/`redirect check, and CIS `VirtualServer` `Status: Ok` with zero Ingress conflicts.
- **[Scenario 2: Separating Platform Ownership from App Routing with Gateway API & NGF](beyond_ingress_lab_content_mk2.md#scenario-2-separating-platform-ownership-from-app-routing-with-gateway-api--ngf)** *(DevOps Engineer · 10 pts)*
  - **Goals:**
    - (1) Deploy an NGF `Gateway` enforcing `allowedRoutes` namespace-selector boundaries
    - (2) Migrate `rag-web` to an `HTTPRoute` and retire the legacy `Ingress`
    - (3) Confirm unauthorized namespace `HTTPRoute` rejection.
  - **Verification:** `Gateway` `Programmed=True`, legacy `Ingress` retired, authorized route returns `200`, unauthorized namespace `HTTPRoute` rejected (`NotAllowedByListeners`).

### Phase 2: Integrating BIG-IP CIS with NGINX Gateway Fabric
- **[Scenario 3: Bridging BIG-IP CIS and NGINX Gateway Fabric with GatewayLink](beyond_ingress_lab_content_mk2.md#scenario-3-bridging-big-ip-cis-and-nginx-gateway-fabric-with-gatewaylink)** *(Network Engineer · 10 pts)*
  - **Goals:**
    - (1) Connect BIG-IP CIS to NGF data-plane pods via `ExternalLoadBalancer` (GatewayLink)
    - (2) Align `NginxProxy` `/nginx-ready` probing and client-IP preservation (`rewriteClientIP` / `PROXY` protocol)
    - (3) Validate end-to-end `Host` and client-IP propagation.
  - **Verification:** Echo test via BIG-IP VIP confirming header/IP preservation + green `/nginx-ready` BIG-IP pool targeting NGF data-plane endpoints.
- **[Scenario 4: Executing a Zero-Downtime Canary Cutover with Gateway API Traffic Splitting](beyond_ingress_lab_content_mk2.md#scenario-4-executing-a-zero-downtime-canary-cutover-with-gateway-api-traffic-splitting)** *(DevOps Engineer · 10 pts)*
  - **Goals:**
    - (1) Route `X-Canary: true` requests 100% deterministically to `rag-api-v2`
    - (2) Implement a 90/10 weighted `HTTPRoute` split (`rag-api-v1` / `rag-api-v2`) without altering BIG-IP CIS
    - (3) Add `ResponseHeaderModifier` route telemetry with zero dropped requests.
  - **Verification:** 20 canary requests (`100% v2` + response headers) + 100 standard requests (`~90% v1 / ~10% v2`) + CIS stability check.

### Phase 3: Security Hardening, Post-Mythos Patching & GitOps Guardrails
- **[Scenario 5: Enforcing Zero-Trust Ingress Boundaries & End-to-End TLS Across CIS and NGF](beyond_ingress_lab_content_mk2.md#scenario-5-enforcing-zero-trust-ingress-boundaries--end-to-end-tls-across-cis-and-ngf)** *(SecOps Engineer · 10 pts)*
  - **Goals:**
    - (1) Isolate `/admin/reindex` from external access while preserving internal cluster access
    - (2) Enable TLS re-encryption between BIG-IP (`TLSProfile`) and NGF's HTTPS listener
    - (3) Enforce upstream CA verification from NGF to the backend via `BackendTLSPolicy`.
  - **Verification:** External `/admin/reindex` returns `403`/`404` (internal `200`), `/rag/` returns `200`, BIG-IP-to-NGF TLS verified, `BackendTLSPolicy` `Accepted=True`.
- **[Scenario 6: Rapid Post-Mythos CVE Remediation — Upgrading NGINX & NGF with Zero Dropped Requests](beyond_ingress_lab_content_mk2.md#scenario-6-rapid-post-mythos-cve-remediation--upgrading-nginx--ngf-with-zero-dropped-requests)** *(DevSecOps Engineer · 10 pts)*
  - **Goals:**
    - (1) Audit pre-patch NGINX/NGF container images
    - (2) Harden HA (`replicas >= 2`), `PodDisruptionBudget`, and graceful draining aligned with CIS `/nginx-ready`
    - (3) Execute rolling upgrade under load with zero `5xx` errors and mitigate the CVE probe.
  - **Verification:** 100% of NGF/NGINX pods match patched tag, PDB/HA verified, `0` dropped requests during continuous load, CVE probe safely rejected.
- **[Scenario 7: Mitigating Automated Scrapers & Burst Abuse Across BIG-IP CIS and NGF](beyond_ingress_lab_content_mk2.md#scenario-7-mitigating-automated-scrapers--burst-abuse-across-big-ip-cis-and-ngf)** *(SecOps Engineer · 10 pts)*
  - **Goals:**
    - (1) Reject `User-Agent: rag-scraper/1.0` (`403`)
    - (2) Attach a route-scoped NGF `RateLimitPolicy` on `rag-api` keyed on preserved real client IP (`429`)
    - (3) Keep legitimate concurrent users and static `/rag` assets returning `200`.
  - **Verification:** Compliant users (`200`), bad scraper signature (`403`), Client A burst triggers `429` while Client B and `/rag/` remain `200`.
- **[Scenario 8: Enforcing Policy-as-Code Guardrails for Gateway API & CIS Manifests](beyond_ingress_lab_content_mk2.md#scenario-8-enforcing-policy-as-code-guardrails-for-gateway-api--cis-manifests)** *(DevSecOps Engineer · 10 pts)*
  - **Goals:**
    - (1) Remediate wildcard hostnames, unapproved `GatewayClass`, and TLS violations
    - (2) Author a least-privilege cross-namespace `ReferenceGrant`
    - (3) Pass policy-as-code checks (while rejecting negative fixtures) and reconcile cleanly.
  - **Verification:** Negative fixtures fail policy check; remediated manifests pass CI check, reconcile `Accepted=True` / `ResolvedRefs=True`, and return `200`.

### Phase 4: AI-Powered RAG Routing & Security with NGINX Gateway Fabric
- **[Scenario 9: AI-Aware Traffic Routing & Streaming Optimization with NGINX Gateway Fabric](beyond_ingress_lab_content_mk2.md#scenario-9-ai-aware-traffic-routing--streaming-optimization-with-nginx-gateway-fabric)** *(AI Engineer · 10 pts)*
  - **Goals:**
    - (1) Eliminate SSE token-streaming stalls and 60s timeouts via NGF `ProxySettingsPolicy`
    - (2) Route `X-Model-Tier: pro` to `llm-pro` (or `InferencePool`) and default queries to `llm-fast`
    - (3) Tune upstream keepalives (`UpstreamSettingsPolicy`) for low-TTFT concurrency.
  - **Verification:** SSE TTFT < 2s completing past 65s; `X-Model-Tier: pro` hits `llm-pro` and default hits `llm-fast`; concurrency check passes with `Accepted=True` policies.
- **[Scenario 10: Hardening AI Inference Endpoints Against Oversized Prompts & Token Exhaustion](beyond_ingress_lab_content_mk2.md#scenario-10-hardening-ai-inference-endpoints-against-oversized-prompts--token-exhaustion)** *(AI Engineer · 10 pts)*
  - **Goals:**
    - (1) Enforce `ClientSettingsPolicy` payload bounds (`413` at NGF before hitting GPU pods)
    - (2) Apply stricter `RateLimitPolicy` limits on `llm-pro` (`429`) while preserving `llm-fast` (`200`)
    - (3) Block external access to `/v1/models/internal` (`403`/`404`).
  - **Verification:** 2 KB prompt (`200`), 2 MB payload (`413` with zero backend pod logs), `llm-pro` burst (`429` while `llm-fast` stays `200`), internal model path (`403`/`404`).

---

## 6. Framework Compliance Checklist

| Framework Requirement (`Lab Development Framework Requirements FY27.docx`) | Status | Implementation |
|---|---|---|
| Single onboarding Markdown file (`lab_framework_onboard.md` schema) | Met | (beyond_ingress_lab_content_mk2.md) |
| Five-part narrative (`Persona → Situation → Goals → Action → Result`) | Met | Applied across all 10 scenarios (3 goals per scenario) |
| Outcome-based low-guidance tasks (reasoning over click-and-go) | Met | Action sections specify multi-goal engineering outcomes, not step-by-step clicks |
| Max 2 Hints per scenario (10 / 8 / 5 pts) & zero UI screenshots | Met | 2 text-only hints per scenario; scoring table included |
| Built-in programmatic verification (`curl`, `kubectl`, validation scripts) | Met | Defined per scenario covering all 30 goals |
| Product scope restriction | Met | Strictly **NGINX**, **NGINX Gateway Fabric (NGF)**, and **BIG-IP CIS** |
