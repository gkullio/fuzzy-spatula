#!/usr/bin/env bash
# =============================================================================
# AppWorld FY27 — Lab 5 Kubernetes Cleanup & Reset Script
#
# Resets Kubernetes resources on the remote App-Backend host (default 10.1.1.6)
# using variables from ../dev-context.yaml (with uppercase env overrides).
# Never installs or uninstalls k3s locally on k3s-jumphost.
#
# Modes:
#   Default            Uninstalls Lab 5 Helm releases, namespaces, Lab 5 CRDs,
#                      stops the lab portal, and cleans Jump-Host staging files
#                      while keeping k3s running on App-Backend.
#   --full-k3s-reset   Completely uninstalls k3s (/usr/local/bin/k3s-uninstall.sh)
#                      on the remote App-Backend host and removes ~/.kube/config.
#   --purge-all        Full wipe: stops portal on LAB_PORT (3000), uninstalls k3s
#                      on App-Backend, removes all k3s/kubectl/helm items, and
#                      cleans jump-host artifacts while preserving f5-aw-lab-framework.
#   --reset-lab-guide  Stops portal on port 3000, removes data/lab.db, and
#                      restarts the portal on port 3000.
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
FRAMEWORK_DIR="$(cd "${LAB_DIR}/../.." && pwd)"
CONTEXT_FILE="${CONTEXT_FILE:-${LAB_DIR}/dev-context.yaml}"
WORK_DIR="${WORK_DIR:-${HOME}/.lab05-deploy}"

FULL_K3S_RESET=false
PURGE_ALL=false
STOP_PORTAL=false
RESET_LAB_GUIDE=false
KEEP_ASSETS=false
PURGE_GATEWAY_CRDS=false
RESET_NETWORK=false
CLEAN_BIGIP=false
AUTO_YES=false
DRY_RUN=false

log()  { printf '\033[1;34m[INFO]\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m[OK]\033[0m   %s\n' "$*"; }
warn() { printf '\033[1;33m[WARN]\033[0m %s\n' "$*"; }
err()  { printf '\033[1;31m[ERR]\033[0m  %s\n' "$*" >&2; }
die()  { err "$*"; exit 1; }

usage() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Resets Lab 5 Kubernetes state on the remote App-Backend instance (default 10.1.1.6)
using variables from dev-context.yaml (or matching uppercase env overrides).

Options:
  --context-file PATH     Path to dev-context.yaml (default: ${LAB_DIR}/dev-context.yaml)
  --full-k3s-reset        Run k3s-uninstall.sh on App-Backend and remove ~/.kube/config
  --purge-all             Wipe everything: stop portal on port 3000, uninstall k3s on
                          App-Backend, remove kubectl/helm/kubeconfig, /etc/hosts entry,
                          staging assets, and ~/nginx (preserves ~/f5-aw-lab-framework)
  --stop-portal           Stop any lab portal process running on LAB_PORT (default 3000)
  --reset-lab-guide       Stop portal on port 3000, remove data/lab.db, and restart portal
  --purge-gateway-crds    Also delete Gateway API CRDs (*.gateway.networking.k8s.io)
  --keep-assets           Keep ~/.lab05-deploy, ~/ticket06-cve-upgrade, ~/gitops-gateway-guardrails
  --reset-network         With --full-k3s-reset, also remove /etc/netplan/60-k8s-dataplane.yaml
  --clean-bigip           Also remove Lab 5 partition/iRules on BIG-IP via iControl REST
  -y, --yes               Skip interactive confirmation prompt
  --dry-run               Print planned cleanup actions without making changes
  -h, --help              Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --context-file)       CONTEXT_FILE="$2"; shift 2 ;;
    --full-k3s-reset)     FULL_K3S_RESET=true; shift ;;
    --purge-all)          PURGE_ALL=true; FULL_K3S_RESET=true; PURGE_GATEWAY_CRDS=true; STOP_PORTAL=true; shift ;;
    --stop-portal)        STOP_PORTAL=true; shift ;;
    --reset-lab-guide)    RESET_LAB_GUIDE=true; shift ;;
    --purge-gateway-crds) PURGE_GATEWAY_CRDS=true; shift ;;
    --keep-assets)        KEEP_ASSETS=true; shift ;;
    --reset-network)      RESET_NETWORK=true; shift ;;
    --clean-bigip)        CLEAN_BIGIP=true; shift ;;
    -y|--yes)             AUTO_YES=true; shift ;;
    --dry-run)            DRY_RUN=true; shift ;;
    -h|--help)            usage; exit 0 ;;
    *)                    die "Unknown option: $1 (use --help)" ;;
  esac
done

load_dev_context() {
  local file="$1"
  [[ -f "$file" ]] || return 0
  local line key val upper_key
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    [[ "$line" =~ ^[[:space:]]*# ]] && continue
    [[ "$line" =~ ^[[:space:]]*$ ]] && continue
    if [[ "$line" =~ ^([a-zA-Z0-9_]+):[[:space:]]*(.*)$ ]]; then
      key="${BASH_REMATCH[1]}"
      val="${BASH_REMATCH[2]}"
      [[ -z "$val" ]] && continue
      val="${val#"${val%%[![:space:]]*}"}"
      val="${val%"${val##*[![:space:]]}"}"
      if [[ "$val" =~ ^\"(.*)\"$ ]] || [[ "$val" =~ ^\'(.*)\'$ ]]; then
        val="${BASH_REMATCH[1]}"
      fi
      upper_key="$(printf '%s' "$key" | tr '[:lower:]' '[:upper:]')"
      if [[ -z "${!upper_key+x}" ]]; then
        export "${upper_key}=${val}"
      fi
    fi
  done < "$file"
}

load_dev_context "$CONTEXT_FILE"

BIGIP_HOST="${BIGIP_HOST:-10.1.1.4}"
BIGIP_USER="${BIGIP_USER:-admin}"
BIGIP_PASS="${BIGIP_PASS:-admin}"
BIGIP_PARTITION="${BIGIP_PARTITION:-k8s}"

K8S_HOST="${K8S_HOST:-10.1.1.6}"
K8S_USER="${K8S_USER:-ubuntu}"
K8S_PASS="${K8S_PASS:-HelloUDF}"
K8S_NODE_IFACE="${K8S_NODE_IFACE:-ens6}"
K8S_SSH_KEY="${K8S_SSH_KEY:-}"

[[ -n "$K8S_HOST" ]] || die "K8S_HOST must be set to the remote App-Backend host."
case "$K8S_HOST" in
  localhost|127.*|::1|"$(hostname)")
    die "Refusing to target local jump host '${K8S_HOST}'. Kubernetes cleanup targets App-Backend only."
    ;;
esac
if command -v hostname >/dev/null 2>&1; then
  for ip in $(hostname -I 2>/dev/null || true); do
    if [[ "$ip" == "$K8S_HOST" ]]; then
      die "Refusing to target local jump host IP '${K8S_HOST}'. Kubernetes cleanup targets App-Backend only."
    fi
  done
fi

NGF_NAMESPACE="${NGF_NAMESPACE:-nginx-gateway}"
RAG_NAMESPACE="${RAG_NAMESPACE:-rag-app}"
RAG_HOST="${RAG_HOST:-rag.appworld.example}"
CIS_NAMESPACE="${CIS_NAMESPACE:-cis-system}"
NIC_NAMESPACE="${NIC_NAMESPACE:-nginx-ingress}"
LEGACY_NAMESPACE="${LEGACY_NAMESPACE:-legacy-web}"
UNTRUSTED_NAMESPACE="${UNTRUSTED_NAMESPACE:-untrusted-dev}"
STAGING_NAMESPACE="${STAGING_NAMESPACE:-staging-rag}"
SHARED_NAMESPACE="${SHARED_NAMESPACE:-rag-shared}"
LAB_PORT="${LAB_PORT:-3000}"
VERIFIER_PORT="${VERIFIER_PORT:-9090}"

if [[ -z "${KUBECONFIG:-}" && -f "${HOME}/.kube/config" ]]; then
  export KUBECONFIG="${HOME}/.kube/config"
fi
if [[ -n "${KUBECONFIG:-}" && -f "${KUBECONFIG}" ]] && grep -qE 'server:[[:space:]]*https://(127\.0\.0\.1|localhost):' "${KUBECONFIG}"; then
  die "Refusing to operate on a local kubeconfig (${KUBECONFIG})."
fi

k8s_target="${K8S_USER}@${K8S_HOST}"

cat <<EOF
Lab 5 Cleanup Plan (source: ${CONTEXT_FILE})
  Target K8s Host     : ${k8s_target}
  Mode                : $(if [[ "$PURGE_ALL" == "true" ]]; then echo "PURGE ALL (portal:${LAB_PORT} + k3s uninstall + full jumphost wipe)"; elif [[ "$FULL_K3S_RESET" == "true" ]]; then echo "FULL k3s uninstall + wipe"; elif [[ "$RESET_LAB_GUIDE" == "true" ]]; then echo "RESET LAB GUIDE (stop portal:${LAB_PORT}, remove ${LAB_DIR}/data/lab.db, restart portal:${LAB_PORT})"; elif [[ "$STOP_PORTAL" == "true" ]]; then echo "STOP PORTAL (port ${LAB_PORT})"; else echo "Kubernetes resource & namespace reset (keep k3s running)"; fi)
  Namespaces          : ${RAG_NAMESPACE}, ${LEGACY_NAMESPACE}, ${UNTRUSTED_NAMESPACE}, ${STAGING_NAMESPACE}, ${SHARED_NAMESPACE}, ${NGF_NAMESPACE}, ${NIC_NAMESPACE}, ${CIS_NAMESPACE}
  Stop Portal         : port ${LAB_PORT}
  Purge Gateway CRDs  : ${PURGE_GATEWAY_CRDS}
  Keep Jump Assets    : ${KEEP_ASSETS}
  Purge All Jumphost  : ${PURGE_ALL} (kubectl, helm, ~/.kube, /etc/hosts, ~/nginx; keeps ~/f5-aw-lab-framework)
  Reset Network (ens6): ${RESET_NETWORK}
  Clean BIG-IP        : ${CLEAN_BIGIP} (${BIGIP_HOST}, partition=${BIGIP_PARTITION})
EOF

if [[ "$DRY_RUN" == "true" ]]; then
  ok "Dry run complete — no changes made."
  exit 0
fi

if [[ "$AUTO_YES" == "false" ]]; then
  read -r -p "Proceed with cleanup? [y/N]: " reply
  [[ "$reply" =~ ^[Yy]([Ee][Ss])?$ ]] || { warn "Aborted by user."; exit 0; }
fi

ssh_opts=(-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=10)
ssh_k8s() {
  if [[ -n "$K8S_SSH_KEY" ]]; then
    ssh "${ssh_opts[@]}" -i "$K8S_SSH_KEY" "${K8S_USER}@${K8S_HOST}" "$@"
  elif [[ -n "$K8S_PASS" ]] && command -v sshpass >/dev/null 2>&1; then
    SSHPASS="$K8S_PASS" sshpass -e ssh "${ssh_opts[@]}" "${K8S_USER}@${K8S_HOST}" "$@"
  else
    ssh "${ssh_opts[@]}" "${K8S_USER}@${K8S_HOST}" "$@"
  fi
}

SUDO=""
if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  command -v sudo >/dev/null 2>&1 && SUDO="sudo"
fi

# -----------------------------------------------------------------------------
# Stop lab portal on LAB_PORT (default 3000) and any PID-tracked portal process
# -----------------------------------------------------------------------------
stop_portal() {
  log "Stopping lab portal (port ${LAB_PORT})..."
  if [[ -f "${WORK_DIR}/lab-portal.pid" ]]; then
    local pid
    pid="$(cat "${WORK_DIR}/lab-portal.pid" 2>/dev/null || true)"
    if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
      kill "$pid" 2>/dev/null || true
      sleep 1
      kill -9 "$pid" 2>/dev/null || true
    fi
    rm -f "${WORK_DIR}/lab-portal.pid"
  fi

  # Stop any manually launched labctl / engine portal processes on LAB_PORT
  pkill -f "labctl\.js serve" 2>/dev/null || true
  pkill -f "engine/src/server\.js" 2>/dev/null || true
  if command -v fuser >/dev/null 2>&1; then
    $SUDO fuser -k "${LAB_PORT}/tcp" >/dev/null 2>&1 || true
  elif command -v lsof >/dev/null 2>&1; then
    local port_pids
    port_pids="$(lsof -tiTCP:"${LAB_PORT}" -sTCP:LISTEN 2>/dev/null || true)"
    [[ -n "$port_pids" ]] && kill $port_pids 2>/dev/null || true
  elif command -v ss >/dev/null 2>&1; then
    local ss_pids
    ss_pids="$(ss -tlnp "sport = :${LAB_PORT}" 2>/dev/null | sed -n 's/.*pid=\([0-9]\+\).*/\1/p' | sort -u || true)"
    [[ -n "$ss_pids" ]] && kill $ss_pids 2>/dev/null || true
  fi

  # Stop Lab 5 verification server if running
  if [[ -f "${WORK_DIR}/lab-verifier.pid" ]]; then
    local vpid
    vpid="$(cat "${WORK_DIR}/lab-verifier.pid" 2>/dev/null || true)"
    if [[ -n "$vpid" ]] && kill -0 "$vpid" 2>/dev/null; then
      kill "$vpid" 2>/dev/null || true
      sleep 1
      kill -9 "$vpid" 2>/dev/null || true
    fi
    rm -f "${WORK_DIR}/lab-verifier.pid"
  fi
  pkill -f "lab05-verifier\.py" 2>/dev/null || true

  # Stop systemd/docker guide service if export-udf install.sh was used
  if command -v systemctl >/dev/null 2>&1 && systemctl list-unit-files 2>/dev/null | grep -q "beyond-ingress-gateway-api-lab-guide"; then
    $SUDO systemctl disable --now beyond-ingress-gateway-api-lab-guide >/dev/null 2>&1 || true
    $SUDO rm -f /etc/systemd/system/beyond-ingress-gateway-api-lab-guide.service
    $SUDO systemctl daemon-reload >/dev/null 2>&1 || true
  fi
  ok "Portal cleanup checked for port ${LAB_PORT}."
}

stop_portal

start_portal() {
  command -v node >/dev/null 2>&1 || die "node is not installed; cannot start lab portal."
  [[ -f "${FRAMEWORK_DIR}/cli/bin/labctl.js" ]] || die "labctl.js not found at ${FRAMEWORK_DIR}/cli/bin/labctl.js"

  mkdir -p "${WORK_DIR}"
  if [[ -f "${SCRIPT_DIR}/lab05-verifier.py" ]]; then
    log "Starting Lab 5 verification server on port ${VERIFIER_PORT}..."
    export BIGIP_HOST BIGIP_VIP BIGIP_USER BIGIP_PASS BIGIP_PARTITION \
      RAG_HOST RAG_NAMESPACE NGF_NAMESPACE NIC_NAMESPACE CIS_NAMESPACE \
      LEGACY_NAMESPACE UNTRUSTED_NAMESPACE STAGING_NAMESPACE SHARED_NAMESPACE \
      VERIFIER_PORT
    nohup python3 "${SCRIPT_DIR}/lab05-verifier.py" </dev/null > "${WORK_DIR}/lab-verifier.log" 2>&1 &
    echo $! > "${WORK_DIR}/lab-verifier.pid"
  fi

  log "Starting lab portal on port ${LAB_PORT}..."
  (
    cd "${FRAMEWORK_DIR}"
    nohup node cli/bin/labctl.js serve --no-docker --dir "${LAB_DIR}" --port "${LAB_PORT}" </dev/null > "${WORK_DIR}/lab-portal.log" 2>&1 &
    echo $! > "${WORK_DIR}/lab-portal.pid"
  )
  sleep 2
  local new_pid
  new_pid="$(cat "${WORK_DIR}/lab-portal.pid" 2>/dev/null || true)"
  if [[ -n "$new_pid" ]] && kill -0 "$new_pid" 2>/dev/null; then
    ok "Lab portal restarted on http://localhost:${LAB_PORT} (PID ${new_pid}, log: ${WORK_DIR}/lab-portal.log)"
  else
    err "Lab portal failed to stay running. Recent log output:"
    tail -n 20 "${WORK_DIR}/lab-portal.log" >&2 || true
    exit 1
  fi
}

reset_lab_guide() {
  local db_dir="${LAB_DIR}/data"
  log "Removing ${db_dir}/lab.db (and SQLite sidecars if present)..."
  rm -f "${db_dir}/lab.db" "${db_dir}/lab.db-wal" "${db_dir}/lab.db-shm"
  ok "Removed lab.db from ${db_dir}"
  sleep 1
  start_portal
}

if [[ "$RESET_LAB_GUIDE" == "true" && "$PURGE_ALL" == "false" && "$FULL_K3S_RESET" == "false" ]]; then
  reset_lab_guide
  ok "Lab guide reset complete."
  exit 0
fi

if [[ "$STOP_PORTAL" == "true" && "$PURGE_ALL" == "false" && "$FULL_K3S_RESET" == "false" && "$RESET_LAB_GUIDE" == "false" ]]; then
  ok "Portal stopped."
  exit 0
fi

# -----------------------------------------------------------------------------
# Mode A: Full k3s uninstall on remote App-Backend Ubuntu host
# -----------------------------------------------------------------------------
full_k3s_reset() {
  log "Uninstalling k3s on remote App-Backend host ${K8S_USER}@${K8S_HOST}..."
  ssh_k8s "K8S_PASS='${K8S_PASS}' RESET_NETWORK='${RESET_NETWORK}' PURGE_ALL='${PURGE_ALL}' RAG_HOST='${RAG_HOST}' bash -s" <<'REMOTE_EOF'
set -euo pipefail
r_sudo() {
  if [ "$(id -u)" -eq 0 ]; then
    "$@"
  elif sudo -n true 2>/dev/null; then
    sudo "$@"
  else
    printf '%s\n' "${K8S_PASS}" | sudo -S -p '' "$@"
  fi
}

if [ -x /usr/local/bin/k3s-uninstall.sh ]; then
  echo "[remote] Running /usr/local/bin/k3s-uninstall.sh..."
  r_sudo /usr/local/bin/k3s-uninstall.sh
else
  echo "[remote] /usr/local/bin/k3s-uninstall.sh not found (already removed)."
fi

if [ "${RESET_NETWORK}" = "true" ] && [ -f /etc/netplan/60-k8s-dataplane.yaml ]; then
  echo "[remote] Removing /etc/netplan/60-k8s-dataplane.yaml..."
  r_sudo rm -f /etc/netplan/60-k8s-dataplane.yaml
  r_sudo netplan apply || true
fi

if [ "${PURGE_ALL:-false}" = "true" ]; then
  echo "[remote] Removing /etc/hosts entry for ${RAG_HOST} and leftover k3s directories..."
  r_sudo sed -i -E "/[[:space:]]${RAG_HOST}(\$|[[:space:]])/d" /etc/hosts || true
  r_sudo rm -rf /etc/rancher/k3s /var/lib/rancher/k3s
fi
REMOTE_EOF
  ok "Remote k3s uninstalled on ${K8S_HOST}."

  if [[ -d "${HOME}/.kube" ]]; then
    rm -rf "${HOME}/.kube"
    ok "Removed ${HOME}/.kube"
  fi
}

# -----------------------------------------------------------------------------
# Mode B: Reset Kubernetes resources only (keep k3s running)
# -----------------------------------------------------------------------------
reset_k8s_resources() {
  if ! command -v kubectl >/dev/null 2>&1 || ! kubectl cluster-info >/dev/null 2>&1; then
    warn "Kubernetes cluster is not reachable via kubectl; skipping cluster resource cleanup."
    return 0
  fi

  if command -v helm >/dev/null 2>&1; then
    log "Uninstalling Lab 5 Helm releases..."
    helm uninstall vllm-qwen3-32b -n "${RAG_NAMESPACE}" >/dev/null 2>&1 || true
    helm uninstall ngf -n "${NGF_NAMESPACE}" >/dev/null 2>&1 || true
    helm uninstall nic -n "${NIC_NAMESPACE}" >/dev/null 2>&1 || true
    helm uninstall f5-cis -n "${CIS_NAMESPACE}" >/dev/null 2>&1 || true
  fi

  log "Deleting Lab 5 namespaces..."
  for ns in \
    "${RAG_NAMESPACE}" \
    "${LEGACY_NAMESPACE}" \
    "${UNTRUSTED_NAMESPACE}" \
    "${STAGING_NAMESPACE}" \
    "${SHARED_NAMESPACE}" \
    "${NGF_NAMESPACE}" \
    "${NIC_NAMESPACE}" \
    "${CIS_NAMESPACE}"; do
    kubectl delete namespace "$ns" --ignore-not-found --wait=true --timeout=120s || true
  done

  log "Deleting Lab 5 CRDs (CIS, NGF, GAIE) and ClusterRBAC..."
  local crd_groups=("cis.f5.com" "gateway.nginx.org" "inference.networking.k8s.io" "inference.networking.x-k8s.io")
  if [[ "$PURGE_GATEWAY_CRDS" == "true" ]]; then
    crd_groups+=("gateway.networking.k8s.io")
  fi

  local crd
  for grp in "${crd_groups[@]}"; do
    for crd in $(kubectl get crd -o name 2>/dev/null | grep -E "\.${grp}$" || true); do
      kubectl delete "$crd" --ignore-not-found --timeout=60s || true
    done
  done

  # Clean leftover cluster-scoped RBAC/GatewayClass/IngressClass/VAP objects created by Lab 5
  kubectl delete gatewayclass nginx --ignore-not-found >/dev/null 2>&1 || true
  kubectl delete ingressclass "${NIC_INGRESS_CLASS:-nginx-legacy}" --ignore-not-found >/dev/null 2>&1 || true
  for obj in $(kubectl get clusterrole,clusterrolebinding -o name 2>/dev/null | grep -E 'ngf|f5-cis|k8s-bigip-ctlr|nic-nginx-ingress|vllm-qwen3-32b' || true); do
    kubectl delete "$obj" --ignore-not-found >/dev/null 2>&1 || true
  done

  ok "Kubernetes Lab 5 resources reset (k3s remains active)."
}

if [[ "$FULL_K3S_RESET" == "true" ]]; then
  full_k3s_reset
else
  reset_k8s_resources
fi

# -----------------------------------------------------------------------------
# Clean local Jump-Host staging assets (and full jumphost wipe with --purge-all)
# -----------------------------------------------------------------------------
if [[ "$KEEP_ASSETS" == "false" || "$PURGE_ALL" == "true" ]]; then
  log "Removing Jump-Host staging directories (${WORK_DIR}, ~/ticket06-cve-upgrade, ~/gitops-gateway-guardrails)..."
  rm -rf "${WORK_DIR}" "${HOME}/ticket06-cve-upgrade" "${HOME}/gitops-gateway-guardrails"
  ok "Jump-Host staging directories removed."
else
  log "Keeping Jump-Host staging directories (--keep-assets)."
fi

purge_jumphost_all() {
  log "Purging all k3s/Kubernetes client tools, secrets, and /etc/hosts entry from k3s-jumphost (preserving ~/f5-aw-lab-framework)..."
  rm -rf "${HOME}/.kube" "${HOME}/.cache/helm" "${HOME}/.config/helm" "${HOME}/.local/share/helm" "${HOME}/.helm"
  rm -rf "${HOME}/nginx" "${HOME}/npm-install-resolution.txt"

  # Remove kubectl and helm binaries installed on k3s-jumphost
  for bin in /usr/local/bin/kubectl /usr/local/bin/helm; do
    if [[ -e "$bin" ]]; then
      $SUDO rm -f "$bin"
      ok "Removed ${bin}"
    fi
  done

  # Remove RAG_HOST entry from Jump-Host /etc/hosts
  if grep -qE "[[:space:]]${RAG_HOST}(\$|[[:space:]])" /etc/hosts 2>/dev/null; then
    $SUDO sed -i -E "/[[:space:]]${RAG_HOST}(\$|[[:space:]])/d" /etc/hosts
    ok "Removed ${RAG_HOST} from /etc/hosts"
  fi
}

if [[ "$PURGE_ALL" == "true" ]]; then
  purge_jumphost_all
fi

# -----------------------------------------------------------------------------
# Optional BIG-IP cleanup
# -----------------------------------------------------------------------------
if [[ "$CLEAN_BIGIP" == "true" ]]; then
  log "Cleaning Lab 5 partition/iRules on BIG-IP (${BIGIP_HOST})..."
  base_url="https://${BIGIP_HOST}"
  auth="${BIGIP_USER}:${BIGIP_PASS}"
  if curl -skf -u "$auth" "${base_url}/mgmt/tm/sys/version" >/dev/null 2>&1; then
    # Empty AS3 partition if AS3 is installed, then remove partition & iRules
    curl -sk -u "$auth" -X DELETE "${base_url}/mgmt/shared/appsvcs/declare/${BIGIP_PARTITION}" >/dev/null 2>&1 || true
    curl -sk -u "$auth" -X DELETE "${base_url}/mgmt/tm/ltm/rule/~Common~Proxy_Protocol_iRule" >/dev/null 2>&1 || true
    curl -sk -u "$auth" -X DELETE "${base_url}/mgmt/tm/ltm/rule/~Common~gatewaylink_irule" >/dev/null 2>&1 || true
    curl -sk -u "$auth" -X DELETE "${base_url}/mgmt/tm/auth/partition/${BIGIP_PARTITION}" >/dev/null 2>&1 || true
    curl -sk -u "$auth" -X POST -H "Content-Type: application/json" -d '{"command":"save"}' "${base_url}/mgmt/tm/sys/config" >/dev/null 2>&1 || true
    ok "BIG-IP cleanup attempted for partition '${BIGIP_PARTITION}'."
  else
    warn "Cannot reach/authenticate to BIG-IP at ${base_url}; skipping BIG-IP cleanup."
  fi
fi

if [[ "$RESET_LAB_GUIDE" == "true" ]]; then
  reset_lab_guide
fi

ok "Lab 5 cleanup complete."
