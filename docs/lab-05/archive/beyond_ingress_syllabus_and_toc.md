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
**Format:** Pre-Lab (30 min) · Hands-On Execution (90 min) · 10 Outcome-Based Scenarios (100 Points Max)

---

## 1. Executive Summary (For Leadership & Stakeholders)

Modern enterprises adopting Kubernetes face two simultaneous shifts: replacing rigid, annotation-heavy `Ingress` resources with the role-oriented **Kubernetes Gateway API**, and safely exposing **AI-powered workloads (such as RAG and LLM inference)** behind enterprise perimeter infrastructure.

This lab equips practitioners across five real-world engineering personas—**Network Engineer, DevOps Engineer, SecOps Engineer, DevSecOps Engineer, and AI Engineer**—to build, secure, patch, and optimize an end-to-end Kubernetes traffic architecture using **BIG-IP Container Ingress Services (CIS)**, **NGINX Gateway Fabric (NGF)**, and **NGINX**.

Rather than following "click-and-go" step-by-step instructions, participants are placed in realistic operational situations with **outcome-based objectives**, automated programmatic verification, and a **two-tier Hint system** (10 pts without hints, 8 pts with Hint 1, 5 pts with Hint 2) that rewards architectural reasoning and troubleshooting.

---

## 2. Learning Goals & Measurable Outcomes

By completing this lab, participants will be able to:

1. **Articulate & Execute the Move from Ingress to Gateway API:** Diagnose the operational limits of shared `Ingress` annotations and implement role-separated `GatewayClass`, `Gateway`, and `HTTPRoute` resources on NGINX Gateway Fabric.
2. **Integrate Enterprise Edge with In-Cluster Fabric:** Connect external BIG-IP (via **BIG-IP CIS**) to **NGINX Gateway Fabric** using **GatewayLink (`ExternalLoadBalancer` + `NginxProxy`)**, eliminating BIG-IP pod-churn while preserving client IP and health-check accuracy.
3. **Operate Safe, Portable Traffic Management:** Execute zero-downtime canary cutovers using native Gateway API weighted traffic splitting and header matching—without touching perimeter BIG-IP configuration.
4. **Respond Rapidly in a Post-Mythos Threat Landscape:** Audit vulnerable NGINX/NGF container images and perform zero-downtime rolling CVE upgrades coordinated with BIG-IP CIS health probing and graceful pod draining.
5. **Enforce Layered Security & GitOps Guardrails:** Implement end-to-end TLS, zero-trust route isolation, NGF `RateLimitPolicy` abuse mitigation, and policy-as-code validation for Gateway API manifests.
6. **Optimize & Secure AI Traffic with NGF:** Configure NGF streaming/timeout policies (`ProxySettingsPolicy` / `UpstreamSettingsPolicy`), model-tier/AI routing (`HTTPRoute` / `InferencePool`), and prompt-payload & burst protections (`ClientSettingsPolicy` + `RateLimitPolicy`) for a live RAG application.

---

## 3. Time Management & Delivery Structure (120 Minutes Total)

| Segment | Duration | Focus & Delivery Mode |
|---|---|---|
| **Presentation and Pre-Lab** | **30 min** | Architecture briefing (Ingress vs. Gateway API, CIS + NGF GatewayLink pattern, post-Mythos patching mindset, NGF AI capabilities) + friction-free lab access verification. |
| **Phase 1: Foundation & Migration** | **18 min** | Scenarios 1–2: Stabilize BIG-IP CIS edge & migrate to role-separated NGF Gateway API. |
| **Phase 2: Hybrid CIS + NGF Delivery** | **18 min** | Scenarios 3–4: Bridge BIG-IP CIS to NGF via GatewayLink & run portable canary splits. |
| **Phase 3: Security & Post-Mythos Ops** | **34 min** | Scenarios 5–8: Zero-trust TLS, zero-downtime NGINX/NGF CVE patching, rate limiting, and GitOps guardrails. |
| **Phase 4: NGF AI Routing & Security** | **20 min** | Scenarios 9–10: Unbuffered LLM SSE streaming, model-tier routing, and AI payload/burst protection. |

---

## 4. Persona Matrix & Scenario Alignment

| Persona | Scenarios Owned | Core Responsibility in Lab |
|---|---|---|
| **Network Engineer** | Scenarios 1, 3 | Owns north-south BIG-IP CIS virtual servers, health monitors, GatewayLink (`ExternalLoadBalancer`), and client-IP preservation into NGF. |
| **DevOps Engineer** | Scenarios 2, 4 | Owns cluster-level `Gateway` listener boundaries, namespace isolation (`allowedRoutes`), and zero-downtime Gateway API canary routing. |
| **SecOps Engineer** | Scenarios 5, 7 | Owns zero-trust route separation, end-to-end TLS enforcement across BIG-IP ↔ NGF, and edge/fabric scraper & burst mitigation. |
| **DevSecOps Engineer** | Scenarios 6, 8 | Owns rapid post-Mythos NGINX/NGF CVE rolling remediation with zero dropped requests and policy-as-code Gateway API GitOps guardrails. |
| **AI Engineer** | Scenarios 9, 10 | Owns LLM SSE streaming optimization, `llm-fast` vs. `llm-pro` model routing, and NGF protections against oversized prompts & GPU token exhaustion. |

---

## 5. Table of Contents & Lab Wireframe (All 10 Scenarios)

### Phase 1: Legacy Baseline & The Case for Gateway API
- **[Scenario 1: Untangling Ingress Sprawl at the BIG-IP CIS Edge](beyond_ingress_lab_content.md#scenario-1-untangling-ingress-sprawl-at-the-big-ip-cis-edge)** *(Network Engineer · 10 pts)*
  - **Outcome:** Resolve conflicting Ingress/CIS bindings and health monitors so BIG-IP VIP traffic reaches the cluster with 0% `503` errors.
  - **Verification:** 20-request HTTPS probe + CIS `VirtualServer` & pool member health check.
- **[Scenario 2: Separating Platform Ownership from App Routing with Gateway API & NGF](beyond_ingress_lab_content.md#scenario-2-separating-platform-ownership-from-app-routing-with-gateway-api--ngf)** *(DevOps Engineer · 10 pts)*
  - **Outcome:** Deploy an NGF `Gateway` enforcing `allowedRoutes` namespace boundaries and migrate `rag-web` to an `HTTPRoute`.
  - **Verification:** `Gateway` `Programmed=True`, authorized route returns `200`, unauthorized namespace `HTTPRoute` rejected (`NotAllowedByListeners`).

### Phase 2: Integrating BIG-IP CIS with NGINX Gateway Fabric
- **[Scenario 3: Bridging BIG-IP CIS and NGINX Gateway Fabric with GatewayLink](beyond_ingress_lab_content.md#scenario-3-bridging-big-ip-cis-and-nginx-gateway-fabric-with-gatewaylink)** *(Network Engineer · 10 pts)*
  - **Outcome:** Connect BIG-IP CIS to NGF data-plane pods using `ExternalLoadBalancer` (GatewayLink) and `NginxProxy` with `Host` and client-IP preservation.
  - **Verification:** Echo test via BIG-IP VIP confirming header/IP preservation + pool targeting NGF data-plane endpoints.
- **[Scenario 4: Executing a Zero-Downtime Canary Cutover with Gateway API Traffic Splitting](beyond_ingress_lab_content.md#scenario-4-executing-a-zero-downtime-canary-cutover-with-gateway-api-traffic-splitting)** *(DevOps Engineer · 10 pts)*
  - **Outcome:** Implement a 90/10 weighted `HTTPRoute` split (`rag-api-v1` / `rag-api-v2`) plus deterministic `X-Canary: true` routing without altering BIG-IP CIS.
  - **Verification:** 20 canary requests (`100% v2`) + 100 standard requests (`~90% v1 / ~10% v2`).

### Phase 3: Security Hardening, Post-Mythos Patching & GitOps Guardrails
- **[Scenario 5: Enforcing Zero-Trust Ingress Boundaries & End-to-End TLS Across CIS and NGF](beyond_ingress_lab_content.md#scenario-5-enforcing-zero-trust-ingress-boundaries--end-to-end-tls-across-cis-and-ngf)** *(SecOps Engineer · 10 pts)*
  - **Outcome:** Block external access to `/admin/reindex` and enable TLS re-encryption from BIG-IP (CIS) to NGF.
  - **Verification:** External `/admin/reindex` returns `403`/`404`, `/rag/` returns `200`, BIG-IP-to-NGF connection verified encrypted.
- **[Scenario 6: Rapid Post-Mythos CVE Remediation — Upgrading NGINX & NGF with Zero Dropped Requests](beyond_ingress_lab_content.md#scenario-6-rapid-post-mythos-cve-remediation--upgrading-nginx--ngf-with-zero-dropped-requests)** *(DevSecOps Engineer · 10 pts)*
  - **Outcome:** Audit unpatched NGINX/NGF images, align HA replicas and graceful CIS draining, and upgrade to the patched release with zero `5xx` errors under load.
  - **Verification:** All NGF/NGINX pods match patched image tag, `0` dropped requests during continuous load, CVE probe safely mitigated.
- **[Scenario 7: Mitigating Automated Scrapers & Burst Abuse Across BIG-IP CIS and NGF](beyond_ingress_lab_content.md#scenario-7-mitigating-automated-scrapers--burst-abuse-across-big-ip-cis-and-ngf)** *(SecOps Engineer · 10 pts)*
  - **Outcome:** Reject abusive `User-Agent` scrapers (`403`) and enforce NGF `RateLimitPolicy` (`429`) on `/api/v1/query` without disrupting legitimate traffic.
  - **Verification:** Normal query (`200`), bad scraper signature (`403`), rapid 30-request burst triggers `429`.
- **[Scenario 8: Enforcing Policy-as-Code Guardrails for Gateway API & CIS Manifests](beyond_ingress_lab_content.md#scenario-8-enforcing-policy-as-code-guardrails-for-gateway-api--cis-manifests)** *(DevSecOps Engineer · 10 pts)*
  - **Outcome:** Remediate unsafe wildcard hostnames and missing cross-namespace `ReferenceGrant` objects so GitOps policy validation passes.
  - **Verification:** Negative fixtures fail policy check; remediated manifests pass CI check and reconcile `Accepted=True` / `ResolvedRefs=True`.

### Phase 4: AI-Powered RAG Routing & Security with NGINX Gateway Fabric
- **[Scenario 9: AI-Aware Traffic Routing & Streaming Optimization with NGINX Gateway Fabric](beyond_ingress_lab_content.md#scenario-9-ai-aware-traffic-routing--streaming-optimization-with-nginx-gateway-fabric)** *(AI Engineer · 10 pts)*
  - **Outcome:** Eliminate SSE token-streaming stalls via NGF proxy/upstream settings and route inference requests across `llm-fast` and `llm-pro` pools.
  - **Verification:** SSE TTFT < 2s with full stream completion; `X-Model-Tier: pro` hits `llm-pro` and default hits `llm-fast`.
- **[Scenario 10: Hardening AI Inference Endpoints Against Oversized Prompts & Token Exhaustion](beyond_ingress_lab_content.md#scenario-10-hardening-ai-inference-endpoints-against-oversized-prompts--token-exhaustion)** *(AI Engineer · 10 pts)*
  - **Outcome:** Enforce `ClientSettingsPolicy` payload bounds (`413`), tighter `RateLimitPolicy` limits on `llm-pro` (`429`), and block internal model paths (`/v1/models/internal`).
  - **Verification:** 2 KB prompt (`200`), 2 MB payload (`413` at NGF), `llm-pro` burst (`429`), internal model path (`403`/`404`).

---

## 6. Framework Compliance Checklist

| Framework Requirement (`Lab Development Framework Requirements FY27.docx`) | Status | Implementation |
|---|---|---|
| Single onboarding Markdown file (`lab_framework_onboard.md` schema) | Met | [beyond_ingress_lab_content.md](beyond_ingress_lab_content.md) |
| Five-part narrative (`Persona → Situation → Goal → Action → Result`) | Met | Applied across all 10 scenarios |
| Outcome-based low-guidance tasks (reasoning over click-and-go) | Met | Action sections specify engineering goals, not step-by-step clicks |
| Max 2 Hints per scenario (10 / 8 / 5 pts) & zero UI screenshots | Met | 2 text-only hints per scenario; scoring table included |
| Built-in programmatic verification (`curl`, `kubectl`, validation scripts) | Met | Defined per scenario with explicit expected outcomes |
| Product scope restriction | Met | Strictly **NGINX**, **NGINX Gateway Fabric (NGF)**, and **BIG-IP CIS** |
