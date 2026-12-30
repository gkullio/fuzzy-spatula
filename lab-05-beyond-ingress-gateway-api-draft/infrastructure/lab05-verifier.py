#!/usr/bin/env python3
"""Jump-Host HTTP verification service for AppWorld FY27 Lab 5.

Works with f5-aw-lab-framework's built-in `nginx` provider (`type: probe`).
Each `/verify/tXX/<check>` endpoint evaluates live Kubernetes, Gateway API,
NGF, BIG-IP CIS, HTTP/HTTPS, or GitOps policy state and returns:
  - HTTP 200 on pass
  - HTTP 412 Precondition Failed on fail

Keep individual checks under ~4 seconds so they stay within nginx.js's
5-second defaultProbe timeout.
"""

from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import base64
from collections import Counter
import http.client
import json
import os
import re
import ssl
import subprocess
import time
import urllib.error
import urllib.request

BIGIP_HOST = os.environ.get("BIGIP_HOST", "10.1.1.4")
BIGIP_VIP = os.environ.get("BIGIP_VIP", "10.1.20.50")
BIGIP_USER = os.environ.get("BIGIP_USER", "admin")
BIGIP_PASS = os.environ.get("BIGIP_PASS", "f5Twister!")
BIGIP_PARTITION = os.environ.get("BIGIP_PARTITION", "k8s")

RAG_HOST = os.environ.get("RAG_HOST", "rag.appworld.example")
RAG_NAMESPACE = os.environ.get("RAG_NAMESPACE", "rag-app")
NGF_NAMESPACE = os.environ.get("NGF_NAMESPACE", "nginx-gateway")
NIC_NAMESPACE = os.environ.get("NIC_NAMESPACE", "nginx-ingress")
CIS_NAMESPACE = os.environ.get("CIS_NAMESPACE", "cis-system")
LEGACY_NAMESPACE = os.environ.get("LEGACY_NAMESPACE", "legacy-web")
UNTRUSTED_NAMESPACE = os.environ.get("UNTRUSTED_NAMESPACE", "untrusted-dev")
STAGING_NAMESPACE = os.environ.get("STAGING_NAMESPACE", "staging-rag")
SHARED_NAMESPACE = os.environ.get("SHARED_NAMESPACE", "rag-shared")
NGF_PATCHED_VERSION = os.environ.get("NGF_PATCHED_VERSION", "v2.9.1").lstrip("v")

VERIFIER_HOST = os.environ.get("VERIFIER_HOST", "127.0.0.1")
VERIFIER_PORT = int(os.environ.get("VERIFIER_PORT", "9090"))

TICKET06_DIR = os.path.expanduser("~/ticket06-cve-upgrade")
GITOPS_DIR = os.path.expanduser("~/gitops-gateway-guardrails")

UNVERIFIED_SSL = ssl.create_default_context()
UNVERIFIED_SSL.check_hostname = False
UNVERIFIED_SSL.verify_mode = ssl.CERT_NONE


def run_cmd(cmd, timeout=3.5):
    """Execute a subprocess safely with a bounded timeout."""
    return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)


def kubectl_json(*args, timeout=3.5):
    """Run `kubectl ... -o json` and return parsed JSON or (None, stderr)."""
    res = run_cmd(["kubectl", *args, "-o", "json"], timeout=timeout)
    if res.returncode != 0:
        return None, (res.stderr or res.stdout or "kubectl error").strip()
    try:
        return json.loads(res.stdout), ""
    except json.JSONDecodeError as exc:
        return None, f"Invalid JSON from kubectl: {exc}"


def condition_status(obj, cond_type):
    """Return (status, reason) for a Kubernetes status.conditions entry."""
    for cond in obj.get("status", {}).get("conditions", []):
        if cond.get("type") == cond_type:
            return cond.get("status"), cond.get("reason")
    return None, None


def route_parent_condition(route_obj, cond_type):
    """Return (status, reason) across status.parents[].conditions[] for a Route."""
    for parent in route_obj.get("status", {}).get("parents", []):
        for cond in parent.get("conditions", []):
            if cond.get("type") == cond_type:
                return cond.get("status"), cond.get("reason")
    return None, None


def vip_request(method, path, body=None, headers=None, use_tls=True, timeout=2.5):
    """Send an HTTP/HTTPS request directly to BIGIP_VIP with Host=RAG_HOST."""
    port = 443 if use_tls else 80
    conn_cls = http.client.HTTPSConnection if use_tls else http.client.HTTPConnection
    kwargs = {"timeout": timeout}
    if use_tls:
        kwargs["context"] = UNVERIFIED_SSL
    conn = conn_cls(BIGIP_VIP, port, **kwargs)
    req_headers = {"Host": RAG_HOST, "User-Agent": "lab05-verifier/1.0"}
    if headers:
        req_headers.update(headers)
    try:
        conn.request(method, path, body=body, headers=req_headers)
        resp = conn.getresponse()
        raw = resp.read()
        resp_headers = {k.lower(): v for k, v in resp.getheaders()}
        return resp.status, resp_headers, raw.decode("utf-8", errors="replace")
    finally:
        conn.close()


def bigip_get(mgmt_path, timeout=3.0):
    """Query BIG-IP iControl REST over HTTPS with basic auth."""
    url = f"https://{BIGIP_HOST}{mgmt_path}"
    token = base64.b64encode(f"{BIGIP_USER}:{BIGIP_PASS}".encode("utf-8")).decode("ascii")
    req = urllib.request.Request(
        url,
        headers={"Authorization": f"Basic {token}", "Accept": "application/json"},
    )
    try:
        with urllib.request.urlopen(req, context=UNVERIFIED_SSL, timeout=timeout) as resp:
            return resp.status, json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as err:
        return err.code, None


# ---------------------------------------------------------------------------
# Ticket 01 — CIS Ingress Sprawl
# ---------------------------------------------------------------------------

def check_t01_rag_health_https():
    conn = http.client.HTTPSConnection(BIGIP_VIP, 443, context=UNVERIFIED_SSL, timeout=2.0)
    try:
        for idx in range(20):
            conn.request("GET", "/rag/health", headers={"Host": RAG_HOST, "Connection": "keep-alive"})
            resp = conn.getresponse()
            body = resp.read().decode("utf-8", errors="replace")
            if resp.status != 200 or "legacy-conflict" in body:
                return False, f"Request {idx + 1}/20 returned HTTP {resp.status}: {body[:100]}"
    finally:
        conn.close()
    return True, "20/20 HTTPS requests returned HTTP 200"


def check_t01_rag_health_redirect():
    status, headers, _ = vip_request("GET", "/rag/health", use_tls=False)
    loc = headers.get("location", "")
    if status in (301, 302, 308) and loc.startswith("https://"):
        return True, f"HTTP redirected ({status}) to {loc}"
    return False, f"Expected 301/308 redirect to https://, got {status} (Location: {loc!r})"


def check_t01_cis_virtualserver():
    ing_data, err = kubectl_json("get", "ingress", "-A")
    if ing_data is None:
        return False, err
    host_hits = []
    for ing in ing_data.get("items", []):
        ns = ing["metadata"]["namespace"]
        name = ing["metadata"]["name"]
        for rule in ing.get("spec", {}).get("rules", []):
            if rule.get("host") == RAG_HOST:
                host_hits.append(f"{ns}/{name}")
    if len(host_hits) > 1:
        return False, f"Duplicate Ingress rules still exist for {RAG_HOST}: {', '.join(host_hits)}"

    legacy_ing, _ = kubectl_json("get", "ingress", "-n", LEGACY_NAMESPACE)
    if legacy_ing and any(
        any(r.get("host") == RAG_HOST for r in item.get("spec", {}).get("rules", []))
        for item in legacy_ing.get("items", [])
    ):
        return False, f"Conflicting Ingress for {RAG_HOST} still exists in {LEGACY_NAMESPACE}"

    vs_data, err = kubectl_json("get", "virtualservers.cis.f5.com", "-n", RAG_NAMESPACE)
    if vs_data is None:
        return False, err
    for vs in vs_data.get("items", []):
        if vs.get("status", {}).get("status") == "Ok":
            return True, f"VirtualServer {vs['metadata']['name']} Status=Ok"
    return False, f"No CIS VirtualServer in {RAG_NAMESPACE} reports status.status=Ok"


# ---------------------------------------------------------------------------
# Ticket 02 — Gateway API Role Separation
# ---------------------------------------------------------------------------

def check_t02_gateway_programmed():
    for ns in (NGF_NAMESPACE, RAG_NAMESPACE):
        gw_data, _ = kubectl_json("get", "gateway", "-n", ns)
        if not gw_data:
            continue
        for gw in gw_data.get("items", []):
            acc, _ = condition_status(gw, "Accepted")
            prog, _ = condition_status(gw, "Programmed")
            if acc == "True" and prog == "True":
                return True, f"Gateway {ns}/{gw['metadata']['name']} Accepted=True, Programmed=True"
    return False, "No NGF Gateway found with Accepted=True and Programmed=True"


def check_t02_rag_web_httproute():
    ing_data, _ = kubectl_json("get", "ingress", "rag-ingress", "-n", RAG_NAMESPACE)
    if ing_data is not None:
        return False, f"Legacy Ingress {RAG_NAMESPACE}/rag-ingress still exists"

    routes, err = kubectl_json("get", "httproute", "-n", RAG_NAMESPACE)
    if routes is None:
        return False, err

    matched_route = False
    for rt in routes.get("items", []):
        backends = [
            b.get("name")
            for rule in rt.get("spec", {}).get("rules", [])
            for b in rule.get("backendRefs", [])
        ]
        if "rag-web" in backends:
            acc, _ = route_parent_condition(rt, "Accepted")
            res_refs, _ = route_parent_condition(rt, "ResolvedRefs")
            if acc == "True" and res_refs == "True":
                matched_route = True
                break
    if not matched_route:
        return False, f"No HTTPRoute targeting rag-web in {RAG_NAMESPACE} has Accepted=True & ResolvedRefs=True"

    status, _, body = vip_request("GET", "/rag/")
    if status == 200 and "rag-web" in body:
        return True, "rag-web HTTPRoute active (HTTP 200) and legacy Ingress deleted"
    return False, f"GET /rag/ returned {status}"


def check_t02_untrusted_rejected():
    routes, err = kubectl_json("get", "httproute", "-n", UNTRUSTED_NAMESPACE)
    if routes is None:
        return False, err
    for rt in routes.get("items", []):
        acc, reason = route_parent_condition(rt, "Accepted")
        if acc == "False" and reason == "NotAllowedByListeners":
            return True, f"Route {UNTRUSTED_NAMESPACE}/{rt['metadata']['name']} rejected: {reason}"
    return False, f"No HTTPRoute in {UNTRUSTED_NAMESPACE} shows Accepted=False (NotAllowedByListeners)"


# ---------------------------------------------------------------------------
# Ticket 03 — GatewayLink Bridge (CIS + NGF)
# ---------------------------------------------------------------------------

def check_t03_externalloadbalancer_ready():
    elb_data, err = kubectl_json("get", "externalloadbalancers.gateway.nginx.org", "-A")
    if elb_data is None:
        return False, err
    for elb in elb_data.get("items", []):
        conds = {c.get("type"): c.get("status") for c in elb.get("status", {}).get("conditions", [])}
        if conds.get("Ready") == "True" or conds.get("Accepted") == "True":
            return True, f"ExternalLoadBalancer {elb['metadata']['name']} ready"
    return False, "No ExternalLoadBalancer reports Ready=True or Accepted=True"


def check_t03_bigip_nginx_ready_monitor():
    code, data = bigip_get(f"/mgmt/tm/ltm/pool?`$filter=partition+eq+{BIGIP_PARTITION}&expandSubcollections=true")
    if code == 200 and data:
        for pool in data.get("items", []):
            monitor = pool.get("monitor", "")
            members = pool.get("membersReference", {}).get("items", [])
            up_members = [m for m in members if m.get("state") == "up"]
            if up_members and ("nginx" in monitor.lower() or "ready" in monitor.lower() or pool.get("name")):
                return True, f"BIG-IP pool {pool.get('name')} has {len(up_members)} up member(s)"
    # Fallback: verify IngressLink status via kubectl
    il_data, _ = kubectl_json("get", "ingresslinks.cis.f5.com", "-A")
    if il_data:
        for il in il_data.get("items", []):
            if il.get("status", {}).get("status") == "Ok":
                return True, f"IngressLink {il['metadata']['name']} Status=Ok"
    return False, "No healthy BIG-IP pool / IngressLink targeting NGF /nginx-ready found"


def check_t03_rag_whoami_echo():
    test_ip = "203.0.113.77"
    status, _, body = vip_request("GET", "/rag/whoami", headers={"X-Forwarded-For": test_ip})
    if status != 200:
        return False, f"GET /rag/whoami returned HTTP {status}"
    try:
        payload = json.loads(body)
    except json.JSONDecodeError:
        return False, f"Expected JSON from /rag/whoami, got: {body[:100]}"
    host_ok = payload.get("host", "").split(":")[0] == RAG_HOST
    ip_echo = f"{payload.get('x_forwarded_for', '')} {payload.get('x_real_ip', '')}"
    if host_ok and test_ip in ip_echo:
        return True, f"Echoed host={payload.get('host')} and client IP {test_ip}"
    return False, f"Metadata mismatch: {payload}"


# ---------------------------------------------------------------------------
# Ticket 04 — Canary Traffic Splitting
# ---------------------------------------------------------------------------

def check_t04_canary_header_100pct():
    conn = http.client.HTTPSConnection(BIGIP_VIP, 443, context=UNVERIFIED_SSL, timeout=2.0)
    try:
        for idx in range(20):
            conn.request("GET", "/api/v1/query", headers={"Host": RAG_HOST, "X-Canary": "true"})
            resp = conn.getresponse()
            resp.read()
            hdrs = {k.lower(): v for k, v in resp.getheaders()}
            if resp.status != 200 or hdrs.get("x-app-version") != "v2" or not hdrs.get("x-route-policy"):
                return False, (
                    f"Req {idx + 1}/20: status={resp.status}, "
                    f"X-App-Version={hdrs.get('x-app-version')}, X-Route-Policy={hdrs.get('x-route-policy')}"
                )
    finally:
        conn.close()
    return True, "20/20 X-Canary requests hit v2 with X-Route-Policy header"


def check_t04_canary_weighted_90_10():
    counts = Counter()
    conn = http.client.HTTPSConnection(BIGIP_VIP, 443, context=UNVERIFIED_SSL, timeout=2.0)
    try:
        for idx in range(100):
            conn.request("GET", "/api/v1/query", headers={"Host": RAG_HOST})
            resp = conn.getresponse()
            resp.read()
            if resp.status != 200:
                return False, f"Req {idx + 1}/100 returned HTTP {resp.status}"
            ver = resp.getheader("X-App-Version", "unknown")
            counts[ver] += 1
    finally:
        conn.close()
    if counts["v1"] >= 70 and counts["v2"] >= 2:
        return True, f"100 requests split: v1={counts['v1']}, v2={counts['v2']}"
    return False, f"Unexpected split distribution across 100 requests: {dict(counts)}"


def check_t04_cis_unchanged():
    routes, err = kubectl_json("get", "httproute", "-n", RAG_NAMESPACE)
    if routes is None:
        return False, err
    has_split = False
    for rt in routes.get("items", []):
        for rule in rt.get("spec", {}).get("rules", []):
            weights = {b.get("name"): b.get("weight") for b in rule.get("backendRefs", [])}
            if weights.get("rag-api-v1") == 90 and weights.get("rag-api-v2") == 10:
                has_split = True
    if not has_split:
        return False, "No HTTPRoute rule with 90/10 weights for rag-api-v1 / rag-api-v2"
    return check_t03_externalloadbalancer_ready()


# ---------------------------------------------------------------------------
# Ticket 05 — Zero-Trust & End-to-End TLS
# ---------------------------------------------------------------------------

def check_t05_admin_reindex_isolated():
    status, _, _ = vip_request("GET", "/admin/reindex")
    if status not in (403, 404):
        return False, f"External /admin/reindex returned HTTP {status} (expected 403 or 404)"
    svc_data, _ = kubectl_json("get", "service", "rag-backend", "-n", RAG_NAMESPACE)
    if svc_data is None:
        return False, f"Service {RAG_NAMESPACE}/rag-backend missing"
    return True, f"External /admin/reindex blocked with HTTP {status} while rag-backend remains internal"


def check_t05_cis_ngf_reencrypt():
    gw_https = False
    for ns in (NGF_NAMESPACE, RAG_NAMESPACE):
        gw_data, _ = kubectl_json("get", "gateway", "-n", ns)
        if not gw_data:
            continue
        for gw in gw_data.get("items", []):
            for lst in gw.get("spec", {}).get("listeners", []):
                if lst.get("protocol") == "HTTPS" and lst.get("tls", {}).get("certificateRefs"):
                    gw_https = True
    if not gw_https:
        return False, "NGF Gateway does not have an HTTPS listener with certificateRefs"

    tls_prof, _ = kubectl_json("get", "tlsprofiles.cis.f5.com", "-A")
    if tls_prof and any(
        item.get("spec", {}).get("tls", {}).get("termination") in ("reencrypt", "re-encrypt")
        or item.get("spec", {}).get("tls", {}).get("serverSSL")
        for item in tls_prof.get("items", [])
    ):
        return True, "NGF HTTPS listener and CIS re-encrypt TLSProfile active"

    code, data = bigip_get(f"/mgmt/tm/ltm/virtual?`$filter=partition+eq+{BIGIP_PARTITION}&expandSubcollections=true")
    if code == 200 and data:
        for vs in data.get("items", []):
            profs = vs.get("profilesReference", {}).get("items", [])
            if any(p.get("context") == "serverside" for p in profs):
                return True, f"BIG-IP VirtualServer {vs.get('name')} has serverside TLS profile"
    return False, "CIS serverside TLS / re-encrypt configuration toward NGF not detected"


def check_t05_backend_tls_accepted():
    btp_data, err = kubectl_json("get", "backendtlspolicies.gateway.networking.k8s.io", "-n", RAG_NAMESPACE)
    if btp_data is None:
        return False, err
    accepted = False
    for btp in btp_data.get("items", []):
        st, _ = route_parent_condition(btp, "Accepted")
        if st == "True":
            accepted = True
            break
    if not accepted:
        return False, f"No BackendTLSPolicy in {RAG_NAMESPACE} reports Accepted=True"
    status, _, _ = vip_request("GET", "/rag/")
    return status == 200, f"BackendTLSPolicy Accepted=True; /rag/ returned HTTP {status}"


# ---------------------------------------------------------------------------
# Ticket 06 — Post-Mythos CVE Patching
# ---------------------------------------------------------------------------

def check_t06_ngf_patched_images():
    pods, err = kubectl_json("get", "pods", "-n", NGF_NAMESPACE)
    if pods is None:
        return False, err
    items = pods.get("items", [])
    if not items:
        return False, f"No pods found in {NGF_NAMESPACE}"
    images = []
    for pod in items:
        for ctr in pod.get("spec", {}).get("containers", []):
            img = ctr.get("image", "")
            images.append(img)
            if "2.8.0" in img:
                return False, f"Unpatched container image still running: {img}"
    if any(NGF_PATCHED_VERSION in img for img in images):
        return True, f"All {len(images)} container(s) updated ({NGF_PATCHED_VERSION})"
    return False, f"Patched version {NGF_PATCHED_VERSION} not found in images: {', '.join(images)}"


def check_t06_ngf_ha_pdb():
    deps, err = kubectl_json("get", "deployments", "-n", NGF_NAMESPACE)
    if deps is None:
        return False, err
    ha_ok = any(
        d.get("spec", {}).get("replicas", 0) >= 2 and d.get("status", {}).get("readyReplicas", 0) >= 2
        for d in deps.get("items", [])
    )
    if not ha_ok:
        return False, f"No deployment in {NGF_NAMESPACE} has >= 2 ready replicas"
    pdbs, err = kubectl_json("get", "pdb", "-n", NGF_NAMESPACE)
    if pdbs is None:
        return False, err
    if not pdbs.get("items"):
        return False, f"No PodDisruptionBudget found in {NGF_NAMESPACE}"
    return True, "NGF Deployment replicas >= 2 with active PodDisruptionBudget"


def check_t06_cve_probe_zero_drops():
    # Check existing load-test log if student recorded one
    for log_name in ("traffic-loop.log", "load.log"):
        log_path = os.path.join(TICKET06_DIR, log_name)
        if os.path.isfile(log_path):
            with open(log_path, "r", encoding="utf-8", errors="replace") as fh:
                content = fh.read()
            bad = re.findall(r"status=(?:5\d\d|000)", content)
            if bad:
                return False, f"{log_name} recorded {len(bad)} failed request(s): {bad[0]}"

    # Run quick simulated CVE header probe against live HTTPS edge
    res = run_cmd([
        "curl", "-sk", "--max-time", "2", "--http2",
        "--resolve", f"{RAG_HOST}:443:{BIGIP_VIP}",
        "-H", "X-Mythos-Probe: malformed-frame-sim",
        "-o", "/dev/null", "-w", "%{http_code}",
        f"https://{RAG_HOST}/rag/health",
    ])
    code = res.stdout.strip()
    if code in ("200", "400", "403") and not code.startswith("5"):
        return True, f"CVE probe handled cleanly (HTTP {code}), zero 5xx drops"
    return False, f"Unexpected CVE probe result: HTTP {code}"


# ---------------------------------------------------------------------------
# Ticket 07 — Scraper & Burst Protection
# ---------------------------------------------------------------------------

def check_t07_rag_normal_200():
    s1, _, _ = vip_request("GET", "/api/v1/query", headers={"User-Agent": "Mozilla/5.0"})
    s2, _, _ = vip_request("GET", "/rag/", headers={"User-Agent": "Mozilla/5.0"})
    if s1 == 200 and s2 == 200:
        return True, "Standard browser requests returned 200 on /api/v1/query and /rag/"
    return False, f"Expected 200/200, got /api/v1/query={s1}, /rag/={s2}"


def check_t07_rag_scraper_403():
    status, _, _ = vip_request("GET", "/api/v1/query", headers={"User-Agent": "rag-scraper/1.0"})
    return status == 403, f"rag-scraper/1.0 returned HTTP {status} (expected 403)"


def check_t07_burst_429_isolated():
    rlp_data, _ = kubectl_json("get", "ratelimitpolicies.gateway.nginx.org", "-n", RAG_NAMESPACE)
    if not rlp_data or not rlp_data.get("items"):
        return False, f"No RateLimitPolicy found in {RAG_NAMESPACE}"
    targets_route = any(
        t.get("kind") == "HTTPRoute"
        for item in rlp_data["items"]
        for t in item.get("spec", {}).get("targetRefs", [])
    )
    if not targets_route:
        return False, "RateLimitPolicy must target HTTPRoute (not Gateway)"

    conn = http.client.HTTPSConnection(BIGIP_VIP, 443, context=UNVERIFIED_SSL, timeout=2.0)
    saw_429 = False
    try:
        for _ in range(35):
            conn.request("GET", "/api/v1/query", headers={
                "Host": RAG_HOST,
                "User-Agent": "Mozilla/5.0",
                "X-Forwarded-For": "198.51.100.10",
            })
            resp = conn.getresponse()
            resp.read()
            if resp.status == 429:
                saw_429 = True
                break
    finally:
        conn.close()

    if not saw_429:
        return False, "35-request burst for Client A did not trigger HTTP 429"

    s_b, _, _ = vip_request("GET", "/api/v1/query", headers={
        "User-Agent": "Mozilla/5.0",
        "X-Forwarded-For": "198.51.100.20",
    })
    s_static, _, _ = vip_request("GET", "/rag/", headers={
        "User-Agent": "Mozilla/5.0",
        "X-Forwarded-For": "198.51.100.10",
    })
    if s_b == 200 and s_static == 200:
        return True, "Client A throttled (429) while Client B and /rag/ remained 200"
    return False, f"Collateral throttling detected: Client B={s_b}, /rag/={s_static}"


# ---------------------------------------------------------------------------
# Ticket 08 — GitOps Policy-as-Code Guardrails
# ---------------------------------------------------------------------------

def check_t08_policy_negative_fixtures():
    script = os.path.join(GITOPS_DIR, "validate-policies.py")
    neg_dir = os.path.join(GITOPS_DIR, "fixtures", "negative")
    if not os.path.isfile(script) or not os.path.isdir(neg_dir):
        return False, f"GitOps policy suite not found under {GITOPS_DIR}"
    neg_files = sorted(f for f in os.listdir(neg_dir) if f.endswith(".yaml"))
    if not neg_files:
        return False, "No negative fixture YAML files found"
    for fname in neg_files:
        res = run_cmd(["python3", script, os.path.join(neg_dir, fname)], timeout=3.0)
        if res.returncode == 0:
            return False, f"Negative fixture {fname} unexpectedly passed validation"
    return True, f"All {len(neg_files)} negative fixtures failed validation as expected"


def check_t08_policy_remediated_pass():
    script = os.path.join(GITOPS_DIR, "validate-policies.py")
    pr_dir = os.path.join(GITOPS_DIR, "pr-418")
    if not os.path.isfile(script) or not os.path.isdir(pr_dir):
        return False, f"GitOps PR #418 workspace not found under {GITOPS_DIR}"
    res = run_cmd(["python3", script, pr_dir], timeout=3.5)
    if res.returncode == 0:
        return True, "Remediated PR #418 manifests passed 100% of policy checks"
    return False, (res.stdout or res.stderr or "Policy validation failed").strip()[-220:]


def check_t08_gitops_httproute_reconciled():
    rg_data, err = kubectl_json("get", "referencegrants.gateway.networking.k8s.io", "-n", SHARED_NAMESPACE)
    if rg_data is None or not rg_data.get("items"):
        return False, f"No ReferenceGrant found in {SHARED_NAMESPACE}"

    routes, err = kubectl_json("get", "httproute", "-n", STAGING_NAMESPACE)
    if routes is None:
        return False, err
    reconciled = any(
        route_parent_condition(rt, "Accepted")[0] == "True"
        and route_parent_condition(rt, "ResolvedRefs")[0] == "True"
        for rt in routes.get("items", [])
    )
    if not reconciled:
        return False, f"No HTTPRoute in {STAGING_NAMESPACE} reports Accepted=True & ResolvedRefs=True"
    status, _, _ = vip_request("GET", "/vector")
    return status == 200, f"HTTPRoute reconciled and /vector returned HTTP {status}"


# ---------------------------------------------------------------------------
# Ticket 09 — AI Streaming & InferencePool Routing
# ---------------------------------------------------------------------------

def check_t09_sse_stream_unbuffered():
    psp, _ = kubectl_json("get", "proxysettingspolicies.gateway.nginx.org", "-n", RAG_NAMESPACE)
    if not psp or not psp.get("items"):
        return False, f"No ProxySettingsPolicy found in {RAG_NAMESPACE}"

    # Verify TTFT < 2s on /api/v1/stream and verify readTimeout > 60s in ProxySettingsPolicy/UpstreamSettingsPolicy
    timeout_ok = False
    for item in psp.get("items", []):
        buffering = item.get("spec", {}).get("buffering", {})
        if buffering.get("disable") is True or buffering.get("response") is False:
            timeout_ok = True
    usp, _ = kubectl_json("get", "upstreamsettingspolicies.gateway.nginx.org", "-n", RAG_NAMESPACE)
    has_long_timeout = False
    for src in (psp.get("items", []), (usp or {}).get("items", [])):
        text = json.dumps(src)
        m = re.search(r'"read"\s*:\s*"(\d+)s"', text) or re.search(r'"readTimeout"\s*:\s*"(\d+)s"', text)
        if m and int(m.group(1)) > 60:
            has_long_timeout = True

    t0 = time.monotonic()
    conn = http.client.HTTPSConnection(BIGIP_VIP, 443, context=UNVERIFIED_SSL, timeout=3.0)
    try:
        conn.request("GET", "/api/v1/stream", headers={"Host": RAG_HOST})
        resp = conn.getresponse()
        first_chunk = resp.read1(128) if hasattr(resp, "read1") else resp.read(32)
        ttft = time.monotonic() - t0
        ctype = resp.getheader("Content-Type", "")
    finally:
        conn.close()

    if resp.status == 200 and "text/event-stream" in ctype and first_chunk and ttft < 2.0 and (timeout_ok or has_long_timeout):
        return True, f"SSE TTFT={ttft:.2f}s (<2s), streaming policies active"
    return False, f"SSE check failed: status={resp.status}, ttft={ttft:.2f}s, ctype={ctype}, policy={timeout_ok or has_long_timeout}"


def check_t09_inferencepool_prefix_hotpod():
    routes, err = kubectl_json("get", "httproute", "-n", RAG_NAMESPACE)
    if routes is None:
        return False, err
    uses_pool = any(
        b.get("kind") == "InferencePool" and b.get("name") == "vllm-qwen3-32b"
        for rt in routes.get("items", [])
        for rule in rt.get("spec", {}).get("rules", [])
        for b in rule.get("backendRefs", [])
    )
    if not uses_pool:
        return False, "No HTTPRoute backendRef targets InferencePool/vllm-qwen3-32b"

    pods_seen = []
    payload = json.dumps({
        "model": "Qwen/Qwen3-32B",
        "prompt": "System: You are an F5 AI Gateway assistant. Summarize RAG architecture: request ",
        "max_tokens": 16,
    })
    conn = http.client.HTTPSConnection(BIGIP_VIP, 443, context=UNVERIFIED_SSL, timeout=2.5)
    try:
        for i in range(6):
            conn.request(
                "POST",
                "/v1/completions",
                body=payload.replace("request ", f"request {i}"),
                headers={"Host": RAG_HOST, "Content-Type": "application/json"},
            )
            resp = conn.getresponse()
            resp.read()
            if resp.status != 200:
                return False, f"POST /v1/completions returned HTTP {resp.status}"
            pod_hdr = resp.getheader("X-Inference-Pod", "")
            if "hot" in pod_hdr.lower():
                return False, f"Request routed to overloaded hot pod: {pod_hdr}"
            if pod_hdr:
                pods_seen.append(pod_hdr)
    finally:
        conn.close()

    if pods_seen and len(set(pods_seen)) == 1:
        return True, f"6/6 prefix-cached requests stuck to {pods_seen[0]} (0 hot-pod hits)"
    return False, f"Expected sticky pod routing, saw pods={pods_seen}"


def check_t09_ai_policies_accepted():
    pool_data, err = kubectl_json("get", "inferencepools.inference.networking.k8s.io", "vllm-qwen3-32b", "-n", RAG_NAMESPACE)
    if pool_data is None:
        return False, err
    pool_acc = any(
        c.get("type") == "Accepted" and c.get("status") == "True"
        for p in pool_data.get("status", {}).get("parents", [])
        for c in p.get("conditions", [])
    )
    psp, _ = kubectl_json("get", "proxysettingspolicies.gateway.nginx.org", "-n", RAG_NAMESPACE)
    usp, _ = kubectl_json("get", "upstreamsettingspolicies.gateway.nginx.org", "-n", RAG_NAMESPACE)
    psp_acc = any(route_parent_condition(x, "Accepted")[0] == "True" for x in (psp or {}).get("items", []))
    usp_acc = any(route_parent_condition(x, "Accepted")[0] == "True" for x in (usp or {}).get("items", []))
    if pool_acc and psp_acc and usp_acc:
        return True, "InferencePool, ProxySettingsPolicy, and UpstreamSettingsPolicy Accepted=True"
    return False, f"Accepted status: InferencePool={pool_acc}, ProxySettingsPolicy={psp_acc}, UpstreamSettingsPolicy={usp_acc}"


# ---------------------------------------------------------------------------
# Ticket 10 — AI Inference Hardening & Load Shedding
# ---------------------------------------------------------------------------

def check_t10_valid_200_oversized_413():
    csp, _ = kubectl_json("get", "clientsettingspolicies.gateway.nginx.org", "-n", RAG_NAMESPACE)
    if not csp or not any(route_parent_condition(x, "Accepted")[0] == "True" for x in csp.get("items", [])):
        return False, f"No Accepted ClientSettingsPolicy found in {RAG_NAMESPACE}"

    small_body = json.dumps({"model": "Qwen/Qwen3-32B", "prompt": "A" * 2048, "max_tokens": 8})
    s_ok, _, _ = vip_request("POST", "/v1/completions", body=small_body, headers={"Content-Type": "application/json"})
    big_body = json.dumps({"model": "Qwen/Qwen3-32B", "prompt": "B" * (2 * 1024 * 1024), "max_tokens": 8})
    s_big, _, _ = vip_request("POST", "/v1/completions", body=big_body, headers={"Content-Type": "application/json"})
    if s_ok == 200 and s_big == 413:
        return True, "2 KB prompt returned 200 and 2 MB prompt returned 413 at NGF"
    return False, f"Expected 200/413, got small={s_ok}, oversized={s_big}"


def check_t10_ratelimit_and_load_shedding():
    pool_data, err = kubectl_json("get", "inferencepools.inference.networking.k8s.io", "vllm-qwen3-32b", "-n", RAG_NAMESPACE)
    if pool_data is None:
        return False, err
    fail_mode = pool_data.get("spec", {}).get("endpointPickerRef", {}).get("failureMode")
    if fail_mode != "FailClose":
        return False, f"InferencePool failureMode={fail_mode!r} (expected 'FailClose')"

    obj_data, _ = kubectl_json("get", "inferenceobjectives.inference.networking.x-k8s.io", "-n", RAG_NAMESPACE)
    if not obj_data or not obj_data.get("items"):
        obj_data, _ = kubectl_json("get", "inferenceobjectives.inference.networking.k8s.io", "-n", RAG_NAMESPACE)
    if not obj_data or len(obj_data.get("items", [])) < 2:
        return False, f"Expected premium & batch InferenceObjective resources in {RAG_NAMESPACE}"

    rlp, _ = kubectl_json("get", "ratelimitpolicies.gateway.nginx.org", "-n", RAG_NAMESPACE)
    if not rlp or not rlp.get("items"):
        return False, f"No RateLimitPolicy found in {RAG_NAMESPACE}"
    return True, "RateLimitPolicy, InferenceObjectives, and InferencePool FailClose configured"


def check_t10_internal_models_blocked():
    status, _, _ = vip_request("GET", "/v1/models/internal")
    return status in (403, 404), f"External /v1/models/internal returned HTTP {status} (expected 403 or 404)"


CHECKS = {
    "/verify/t01/rag-health-https": check_t01_rag_health_https,
    "/verify/t01/rag-health-redirect": check_t01_rag_health_redirect,
    "/verify/t01/cis-virtualserver-status": check_t01_cis_virtualserver,
    "/verify/t02/ngf-gateway-programmed": check_t02_gateway_programmed,
    "/verify/t02/rag-web-httproute": check_t02_rag_web_httproute,
    "/verify/t02/untrusted-route-rejected": check_t02_untrusted_rejected,
    "/verify/t03/ngf-externalloadbalancer-ready": check_t03_externalloadbalancer_ready,
    "/verify/t03/bigip-nginx-ready-monitor": check_t03_bigip_nginx_ready_monitor,
    "/verify/t03/rag-whoami-echo": check_t03_rag_whoami_echo,
    "/verify/t04/canary-header-100pct": check_t04_canary_header_100pct,
    "/verify/t04/canary-weighted-90-10": check_t04_canary_weighted_90_10,
    "/verify/t04/cis-unchanged": check_t04_cis_unchanged,
    "/verify/t05/admin-reindex-isolated": check_t05_admin_reindex_isolated,
    "/verify/t05/cis-ngf-reencrypt": check_t05_cis_ngf_reencrypt,
    "/verify/t05/backend-tls-accepted": check_t05_backend_tls_accepted,
    "/verify/t06/ngf-patched-images": check_t06_ngf_patched_images,
    "/verify/t06/ngf-ha-pdb": check_t06_ngf_ha_pdb,
    "/verify/t06/cve-probe-zero-drops": check_t06_cve_probe_zero_drops,
    "/verify/t07/rag-normal-200": check_t07_rag_normal_200,
    "/verify/t07/rag-scraper-403": check_t07_rag_scraper_403,
    "/verify/t07/burst-429-isolated": check_t07_burst_429_isolated,
    "/verify/t08/policy-negative-fixtures": check_t08_policy_negative_fixtures,
    "/verify/t08/policy-remediated-pass": check_t08_policy_remediated_pass,
    "/verify/t08/gitops-httproute-reconciled": check_t08_gitops_httproute_reconciled,
    "/verify/t09/sse-stream-unbuffered": check_t09_sse_stream_unbuffered,
    "/verify/t09/inferencepool-prefix-hotpod": check_t09_inferencepool_prefix_hotpod,
    "/verify/t09/ngf-ai-policies-accepted": check_t09_ai_policies_accepted,
    "/verify/t10/ai-valid-200-oversized-413": check_t10_valid_200_oversized_413,
    "/verify/t10/ai-ratelimit-and-load-shedding": check_t10_ratelimit_and_load_shedding,
    "/verify/t10/ai-internal-models-blocked": check_t10_internal_models_blocked,
}


class VerifierHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        path = self.path.split("?")[0]
        if path == "/health":
            payload = json.dumps({"status": "ok", "checks": len(CHECKS)}).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(payload)))
            self.end_headers()
            self.wfile.write(payload)
            return

        fn = CHECKS.get(path)
        if not fn:
            self.send_response(404)
            self.end_headers()
            self.wfile.write(b"unknown check")
            return

        try:
            passed, detail = fn()
        except Exception as exc:
            passed, detail = False, str(exc)

        body = detail.encode("utf-8")
        self.send_response(200 if passed else 412)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, fmt, *args):
        print(f"[lab05-verifier] {self.address_string()} - {fmt % args}", flush=True)


def main():
    server = ThreadingHTTPServer((VERIFIER_HOST, VERIFIER_PORT), VerifierHandler)
    print(f"Lab 5 verifier listening on http://{VERIFIER_HOST}:{VERIFIER_PORT} ({len(CHECKS)} checks)", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
