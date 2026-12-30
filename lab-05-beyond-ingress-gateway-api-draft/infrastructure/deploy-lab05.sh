#!/usr/bin/env bash
# =============================================================================
# AppWorld FY27 — Lab 5 Automated Ubuntu Deployment Script
# Beyond Ingress: Kubernetes Traffic with Gateway API, BIG-IP CIS, and NGF
#
# Automates the three-plane deployment documented in infrastructure.md from
# inside the Ubuntu jump host / lab runner, reading defaults from
# ../dev-context.yaml (with environment variable overrides).
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
FRAMEWORK_DIR="$(cd "${LAB_DIR}/../.." && pwd)"
CONTEXT_FILE="${CONTEXT_FILE:-${LAB_DIR}/dev-context.yaml}"
WORK_DIR="${WORK_DIR:-${HOME}/.lab05-deploy}"

SKIP_PREREQS=false
SKIP_K8S_INSTALL=false
SKIP_BIGIP=false
WITH_PORTAL=false
DRY_RUN=false
AS3_RPM="${AS3_RPM:-}"
NGINX_SECRETS_DIR="${NGINX_SECRETS_DIR:-}"

# -----------------------------------------------------------------------------
# Logging helpers
# -----------------------------------------------------------------------------
log()  { printf '\033[1;34m[INFO]\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m[OK]\033[0m   %s\n' "$*"; }
warn() { printf '\033[1;33m[WARN]\033[0m %s\n' "$*"; }
err()  { printf '\033[1;31m[ERR]\033[0m  %s\n' "$*" >&2; }
die()  { err "$*"; exit 1; }

usage() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Deploys the AppWorld FY27 Lab 5 infrastructure baseline from k3s-jumphost,
strictly installing Kubernetes (k3s) ONLY on the remote App-Backend Ubuntu host
(default 10.1.1.6) using variables from dev-context.yaml (or env overrides).

Options:
  --context-file PATH     Path to dev-context.yaml (default: ${LAB_DIR}/dev-context.yaml)
  --nginx-secrets-dir DIR Directory containing nginx-repo.crt, nginx-repo.key, and nginx-repo.jwt
  --oss-nginx             Use open-source NGINX instead of NGINX Plus for NIC and NGF
  --as3-rpm PATH|URL      Optional AS3 RPM file path or URL to install if AS3 is missing on BIG-IP
  --skip-prereqs          Skip apt packages, kubectl, helm, node, and k3s installation
  --skip-k8s-install      Skip remote k3s installation (use existing remote kubeconfig/cluster)
  --skip-bigip            Skip BIG-IP VE iControl REST setup (partition & iRules)
  --with-portal           Install CLI deps and start labctl serve --no-docker in background
  --dry-run               Print resolved configuration from dev-context.yaml and exit
  -h, --help              Show this help message

Environment variable overrides (take precedence over dev-context.yaml):
  BIGIP_HOST, BIGIP_VIP, BIGIP_USER, BIGIP_PASS, BIGIP_PARTITION,
  K8S_HOST, K8S_USER, K8S_PASS, K8S_NODE_IP, K8S_NODE_IFACE, K8S_NODE_CIDR, K8S_SSH_KEY,
  NGINX_PLUS, NGINX_SECRETS_DIR,
  NGF_NAMESPACE, RAG_NAMESPACE, RAG_HOST, CIS_NAMESPACE, CIS_VERSION,
  CIS_POOL_MEMBER_TYPE, NIC_NAMESPACE, NIC_INGRESS_CLASS,
  NGF_INITIAL_VERSION, NGF_PATCHED_VERSION, GAIE_VERSION,
  LEGACY_NAMESPACE, UNTRUSTED_NAMESPACE, STAGING_NAMESPACE, SHARED_NAMESPACE,
  LAB_PORT
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --context-file)      CONTEXT_FILE="$2"; shift 2 ;;
    --nginx-secrets-dir) NGINX_SECRETS_DIR="$2"; shift 2 ;;
    --oss-nginx)         NGINX_PLUS="false"; shift ;;
    --as3-rpm)           AS3_RPM="$2"; shift 2 ;;
    --skip-prereqs)      SKIP_PREREQS=true; shift ;;
    --skip-k8s-install)  SKIP_K8S_INSTALL=true; shift ;;
    --skip-bigip)        SKIP_BIGIP=true; shift ;;
    --with-portal)       WITH_PORTAL=true; shift ;;
    --dry-run)           DRY_RUN=true; shift ;;
    -h|--help)           usage; exit 0 ;;
    *)                   die "Unknown option: $1 (use --help)" ;;
  esac
done

# -----------------------------------------------------------------------------
# Load variables from dev-context.yaml (top-level key: value -> UPPERCASE)
# Pre-set environment variables always override dev-context.yaml.
# -----------------------------------------------------------------------------
load_dev_context() {
  local file="$1"
  [[ -f "$file" ]] || { warn "dev-context.yaml not found at ${file}; using built-in defaults"; return 0; }

  local line key val upper_key
  while IFS= read -r line || [[ -n "$line" ]]; do
    # Strip CR, comments, leading/trailing whitespace
    line="${line%$'\r'}"
    [[ "$line" =~ ^[[:space:]]*# ]] && continue
    [[ "$line" =~ ^[[:space:]]*$ ]] && continue
    # Match top-level `key: value`
    if [[ "$line" =~ ^([a-zA-Z0-9_]+):[[:space:]]*(.*)$ ]]; then
      key="${BASH_REMATCH[1]}"
      val="${BASH_REMATCH[2]}"
      # Skip YAML block/nested headers like `vars:`
      [[ -z "$val" ]] && continue
      # Strip optional surrounding matching quotes and leading/trailing whitespace safely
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

# Built-in fallback defaults if any variable was omitted from dev-context.yaml
BIGIP_HOST="${BIGIP_HOST:-10.1.1.4}"
BIGIP_VIP="${BIGIP_VIP:-10.1.20.50}"
BIGIP_USER="${BIGIP_USER:-admin}"
BIGIP_PASS="${BIGIP_PASS:-f5Twister!}"
BIGIP_PARTITION="${BIGIP_PARTITION:-k8s}"

K8S_HOST="${K8S_HOST:-10.1.1.6}"
K8S_USER="${K8S_USER:-ubuntu}"
K8S_PASS="${K8S_PASS:-HelloUDF}"
K8S_NODE_IP="${K8S_NODE_IP:-10.1.10.100}"
K8S_NODE_IFACE="${K8S_NODE_IFACE:-ens6}"
K8S_NODE_CIDR="${K8S_NODE_CIDR:-10.1.10.100/24}"
K8S_SSH_KEY="${K8S_SSH_KEY:-}"

assert_remote_k8s_host() {
  [[ -n "$K8S_HOST" ]] || die "K8S_HOST must be set to the remote App-Backend host (never empty)."
  case "$K8S_HOST" in
    localhost|127.*|::1|"$(hostname)")
      die "Refusing to target local jump host '${K8S_HOST}'. Kubernetes must only be installed on App-Backend."
      ;;
  esac
  if command -v hostname >/dev/null 2>&1; then
    local local_ips
    local_ips="$(hostname -I 2>/dev/null || true)"
    for ip in $local_ips; do
      if [[ "$ip" == "$K8S_HOST" ]]; then
        die "Refusing to target local jump host IP '${K8S_HOST}'. Kubernetes must only be installed on App-Backend."
      fi
    done
  fi
}

assert_remote_k8s_host

NGF_NAMESPACE="${NGF_NAMESPACE:-nginx-gateway}"
RAG_NAMESPACE="${RAG_NAMESPACE:-rag-app}"
RAG_HOST="${RAG_HOST:-rag.appworld.example}"

CIS_NAMESPACE="${CIS_NAMESPACE:-cis-system}"
CIS_VERSION="${CIS_VERSION:-v2.20.0}"
CIS_POOL_MEMBER_TYPE="${CIS_POOL_MEMBER_TYPE:-nodeport}"

NIC_NAMESPACE="${NIC_NAMESPACE:-nginx-ingress}"
NIC_INGRESS_CLASS="${NIC_INGRESS_CLASS:-nginx-legacy}"

NGINX_PLUS="${NGINX_PLUS:-true}"
if [[ -z "${NGINX_SECRETS_DIR}" ]]; then
  for candidate in \
    "${FRAMEWORK_DIR}/../nginx/secrets" \
    "${HOME}/nginx/secrets" \
    "${LAB_DIR}/nginx/secrets"; do
    if [[ -d "${candidate}" ]]; then
      NGINX_SECRETS_DIR="$(cd "${candidate}" && pwd)"
      break
    fi
  done
  NGINX_SECRETS_DIR="${NGINX_SECRETS_DIR:-${HOME}/nginx/secrets}"
fi

NGF_INITIAL_VERSION="${NGF_INITIAL_VERSION:-v2.8.0}"
NGF_PATCHED_VERSION="${NGF_PATCHED_VERSION:-v2.9.1}"
GAIE_VERSION="${GAIE_VERSION:-v1.5.0}"

LEGACY_NAMESPACE="${LEGACY_NAMESPACE:-legacy-web}"
UNTRUSTED_NAMESPACE="${UNTRUSTED_NAMESPACE:-untrusted-dev}"
STAGING_NAMESPACE="${STAGING_NAMESPACE:-staging-rag}"
SHARED_NAMESPACE="${SHARED_NAMESPACE:-rag-shared}"
LAB_PORT="${LAB_PORT:-3000}"
VERIFIER_PORT="${VERIFIER_PORT:-9090}"

print_config() {
  local k8s_target="${K8S_USER}@${K8S_HOST}"
  cat <<EOF
Resolved Lab 5 Deployment Configuration (source: ${CONTEXT_FILE})
  BIGIP_HOST           = ${BIGIP_HOST}
  BIGIP_VIP            = ${BIGIP_VIP}
  BIGIP_USER           = ${BIGIP_USER}
  BIGIP_PARTITION      = ${BIGIP_PARTITION}
  K8S_TARGET           = ${k8s_target}${K8S_NODE_IP:+ (node-ip: ${K8S_NODE_IP})}
  RAG_HOST             = ${RAG_HOST}
  NGF_NAMESPACE        = ${NGF_NAMESPACE}
  RAG_NAMESPACE        = ${RAG_NAMESPACE}
  CIS_NAMESPACE        = ${CIS_NAMESPACE} (${CIS_VERSION}, poolMemberType=${CIS_POOL_MEMBER_TYPE})
  NIC_NAMESPACE        = ${NIC_NAMESPACE} (ingressClass=${NIC_INGRESS_CLASS})
  NGINX_PLUS           = ${NGINX_PLUS}${NGINX_PLUS:+ (secrets: ${NGINX_SECRETS_DIR})}
  NGF_INITIAL_VERSION  = ${NGF_INITIAL_VERSION} (patched target: ${NGF_PATCHED_VERSION})
  GAIE_VERSION         = ${GAIE_VERSION}
  NAMESPACES           = ${RAG_NAMESPACE}, ${LEGACY_NAMESPACE}, ${UNTRUSTED_NAMESPACE}, ${STAGING_NAMESPACE}, ${SHARED_NAMESPACE}
  LAB_PORT             = ${LAB_PORT}
  VERIFIER_PORT        = ${VERIFIER_PORT}
  WORK_DIR             = ${WORK_DIR}
EOF
}

print_config
if [[ "$DRY_RUN" == "true" ]]; then
  ok "Dry run complete."
  exit 0
fi

mkdir -p "${WORK_DIR}"

# Helper to elevate only when needed
SUDO=""
if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  command -v sudo >/dev/null 2>&1 || die "Run as root or install sudo."
  SUDO="sudo"
fi

# -----------------------------------------------------------------------------
# Remote SSH / SCP helpers for the dedicated Ubuntu K8s/App host (10.1.1.6)
# -----------------------------------------------------------------------------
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

scp_from_k8s() {
  local remote_path="$1"
  local local_path="$2"
  if [[ -n "$K8S_SSH_KEY" ]]; then
    scp "${ssh_opts[@]}" -i "$K8S_SSH_KEY" "${K8S_USER}@${K8S_HOST}:${remote_path}" "$local_path"
  elif [[ -n "$K8S_PASS" ]] && command -v sshpass >/dev/null 2>&1; then
    SSHPASS="$K8S_PASS" sshpass -e scp "${ssh_opts[@]}" "${K8S_USER}@${K8S_HOST}:${remote_path}" "$local_path"
  else
    scp "${ssh_opts[@]}" "${K8S_USER}@${K8S_HOST}:${remote_path}" "$local_path"
  fi
}

# -----------------------------------------------------------------------------
# Phase 0: Ubuntu Prerequisites, Kubernetes (k3s on 10.1.1.6), CLI Tools & Hosts
# -----------------------------------------------------------------------------
install_remote_k3s() {
  log "Ensuring k3s Kubernetes cluster is installed on remote Ubuntu host ${K8S_USER}@${K8S_HOST}..."
  ssh_k8s "true" || die "Unable to SSH into ${K8S_USER}@${K8S_HOST}. Check network/credentials or pass --local-k8s / --skip-k8s-install."

  local k3s_exec="server --disable=traefik --tls-san=${K8S_HOST} --write-kubeconfig-mode=644"
  if [[ -n "$K8S_NODE_IP" ]]; then
    k3s_exec="${k3s_exec} --node-ip=${K8S_NODE_IP} --tls-san=${K8S_NODE_IP}"
  fi

  ssh_k8s "K8S_PASS='${K8S_PASS}' K3S_EXEC='${k3s_exec}' K8S_NODE_IP='${K8S_NODE_IP}' K8S_NODE_IFACE='${K8S_NODE_IFACE}' K8S_NODE_CIDR='${K8S_NODE_CIDR}' RAG_HOST='${RAG_HOST}' BIGIP_VIP='${BIGIP_VIP}' bash -s" <<'REMOTE_EOF'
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

if ! command -v curl >/dev/null 2>&1; then
  r_sudo apt-get update -y
  r_sudo DEBIAN_FRONTEND=noninteractive apt-get install -y curl ca-certificates
fi

# Pin data-plane interface (e.g. ens6 -> 10.1.10.100/24) without changing default route on ens5
if [ -n "${K8S_NODE_IP}" ] && [ -n "${K8S_NODE_IFACE}" ] && [ -n "${K8S_NODE_CIDR}" ]; then
  if ip link show "${K8S_NODE_IFACE}" >/dev/null 2>&1; then
    if ! ip -4 addr show dev "${K8S_NODE_IFACE}" | grep -qE "[[:space:]]${K8S_NODE_IP}/"; then
      echo "[remote] Configuring ${K8S_NODE_IFACE} with ${K8S_NODE_CIDR} via netplan..."
      r_sudo tee /etc/netplan/60-k8s-dataplane.yaml >/dev/null <<NETPLAN
network:
  version: 2
  ethernets:
    ${K8S_NODE_IFACE}:
      dhcp4: false
      addresses:
        - ${K8S_NODE_CIDR}
NETPLAN
      r_sudo chmod 600 /etc/netplan/60-k8s-dataplane.yaml
      r_sudo netplan apply
    else
      echo "[remote] ${K8S_NODE_IFACE} already has ${K8S_NODE_IP}."
    fi
  else
    echo "[remote] Warning: interface ${K8S_NODE_IFACE} not found; skipping netplan setup."
  fi
fi

need_k3s_install=false
if ! r_sudo systemctl is-active --quiet k3s 2>/dev/null; then
  need_k3s_install=true
elif [ -n "${K8S_NODE_IP}" ] && ! r_sudo grep -q -- "--node-ip=${K8S_NODE_IP}" /etc/systemd/system/k3s.service 2>/dev/null; then
  echo "[remote] Reconfiguring k3s to pin --node-ip=${K8S_NODE_IP}..."
  need_k3s_install=true
fi

if [ "${need_k3s_install}" = "true" ]; then
  echo "[remote] Installing/configuring k3s (${K3S_EXEC})..."
  curl -sfL https://get.k3s.io | INSTALL_K3S_EXEC="${K3S_EXEC}" r_sudo env INSTALL_K3S_EXEC="${K3S_EXEC}" sh -
else
  echo "[remote] k3s service is already active with matching node-ip."
fi

r_sudo chmod 644 /etc/rancher/k3s/k3s.yaml

# Ensure remote host also resolves RAG_HOST -> BIGIP_VIP
if grep -qE "[[:space:]]${RAG_HOST}(\$|[[:space:]])" /etc/hosts; then
  r_sudo sed -i -E "s~^[^#]*[[:space:]]${RAG_HOST}(\$|[[:space:]]).*~${BIGIP_VIP} ${RAG_HOST}~" /etc/hosts
else
  printf '%s %s\n' "${BIGIP_VIP}" "${RAG_HOST}" | r_sudo tee -a /etc/hosts >/dev/null
fi
REMOTE_EOF

  mkdir -p "${HOME}/.kube"
  scp_from_k8s "/etc/rancher/k3s/k3s.yaml" "${HOME}/.kube/config"
  sed -i -E "s~https://(127\.0\.0\.1|localhost):6443~https://${K8S_HOST}:6443~g" "${HOME}/.kube/config"
  chmod 600 "${HOME}/.kube/config"
  export KUBECONFIG="${HOME}/.kube/config"
  ok "Fetched kubeconfig from ${K8S_HOST} -> ${HOME}/.kube/config"
}

install_prereqs() {
  log "Phase 0: Checking Ubuntu jump-host prerequisites, CLI tools, and Kubernetes..."

  local need_apt=false
  for cmd in curl openssl git jq python3 ssh scp; do
    command -v "$cmd" >/dev/null 2>&1 || need_apt=true
  done
  if [[ -z "$K8S_SSH_KEY" && -n "$K8S_PASS" ]]; then
    command -v sshpass >/dev/null 2>&1 || need_apt=true
  fi
  python3 -c "import yaml" >/dev/null 2>&1 || need_apt=true

  if [[ "$need_apt" == "true" ]]; then
    log "Installing base apt packages (curl, openssl, git, jq, sshpass, python3, python3-yaml)..."
    $SUDO apt-get update -y
    $SUDO DEBIAN_FRONTEND=noninteractive apt-get install -y \
      curl openssl git jq openssh-client sshpass ca-certificates gnupg apt-transport-https python3 python3-yaml
  fi

  local arch
  arch="$(dpkg --print-architecture 2>/dev/null || echo amd64)"

  if ! command -v kubectl >/dev/null 2>&1; then
    log "Installing kubectl (${arch})..."
    local k_ver
    k_ver="$(curl -L -s https://dl.k8s.io/release/stable.txt)"
    curl -LO "https://dl.k8s.io/release/${k_ver}/bin/linux/${arch}/kubectl"
    $SUDO install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl
    rm -f kubectl
  fi

  if ! command -v helm >/dev/null 2>&1; then
    log "Installing Helm v3..."
    curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
  fi

  if ! command -v node >/dev/null 2>&1; then
    log "Installing Node.js 20 LTS (for f5-aw-lab-framework)..."
    curl -fsSL https://deb.nodesource.com/setup_20.x | $SUDO -E bash -
    $SUDO apt-get install -y nodejs
  fi

  # Install/connect Kubernetes strictly on remote App-Backend host (never locally on k3s-jumphost)
  if [[ "$SKIP_K8S_INSTALL" == "false" ]]; then
    install_remote_k3s
  fi

  # Ensure KUBECONFIG points to the remote App-Backend kubeconfig (never local k3s)
  if [[ -z "${KUBECONFIG:-}" && -f "${HOME}/.kube/config" ]]; then
    export KUBECONFIG="${HOME}/.kube/config"
  fi
  [[ -n "${KUBECONFIG:-}" && -f "${KUBECONFIG}" ]] || die "KUBECONFIG not found at ${HOME}/.kube/config. Re-run without --skip-k8s-install to fetch it from ${K8S_HOST}."
  if grep -qE 'server:[[:space:]]*https://(127\.0\.0\.1|localhost):' "${KUBECONFIG}"; then
    die "Refusing to use a local kubeconfig (${KUBECONFIG}). Kubernetes must run on App-Backend (${K8S_HOST}), not k3s-jumphost."
  fi

  kubectl cluster-info >/dev/null 2>&1 || die "Kubernetes cluster is not reachable via kubectl."
  kubectl wait --for=condition=Ready node --all --timeout=120s >/dev/null 2>&1 || warn "Timed out waiting for all nodes to report Ready; continuing."
  ok "Kubernetes API reachable: $(kubectl version --short 2>/dev/null || kubectl version | head -n 2 | tr '\n' ' ')"

  # Map RAG_HOST -> BIGIP_VIP in local Jump Host /etc/hosts idempotently
  if grep -qE "[[:space:]]${RAG_HOST}(\$|[[:space:]])" /etc/hosts; then
    $SUDO sed -i -E "s~^[^#]*[[:space:]]${RAG_HOST}(\$|[[:space:]]).*~${BIGIP_VIP} ${RAG_HOST}~" /etc/hosts
  else
    printf '%s %s\n' "${BIGIP_VIP}" "${RAG_HOST}" | $SUDO tee -a /etc/hosts >/dev/null
  fi
  ok "/etc/hosts maps ${RAG_HOST} -> ${BIGIP_VIP}"
}

if [[ "$SKIP_PREREQS" == "false" ]]; then
  install_prereqs
else
  log "Skipping prerequisites (--skip-prereqs)."
fi

# -----------------------------------------------------------------------------
# Phase 1: Prepare BIG-IP VE (AS3 check, k8s partition, iRules, TLS profiles)
# -----------------------------------------------------------------------------
configure_bigip() {
  log "Phase 1: Configuring BIG-IP VE at https://${BIGIP_HOST}..."
  local base_url="https://${BIGIP_HOST}"
  local auth="${BIGIP_USER}:${BIGIP_PASS}"

  if ! curl -skf -u "$auth" "${base_url}/mgmt/tm/sys/version" >/dev/null; then
    die "Cannot reach BIG-IP iControl REST at ${base_url}. Check connectivity/credentials or pass --skip-bigip."
  fi

  # 1. Check AS3 installation
  local as3_info
  as3_info="$(curl -sk -u "$auth" "${base_url}/mgmt/shared/appsvcs/info" || true)"
  if printf '%s' "$as3_info" | jq -e '.version' >/dev/null 2>&1; then
    ok "BIG-IP AS3 installed: version $(printf '%s' "$as3_info" | jq -r '.version')"
  else
    if [[ -n "$AS3_RPM" ]]; then
      log "Installing AS3 RPM from ${AS3_RPM}..."
      local rpm_file="${WORK_DIR}/f5-appsvcs.rpm"
      if [[ "$AS3_RPM" =~ ^https?:// ]]; then
        curl -sSL "$AS3_RPM" -o "$rpm_file"
      else
        cp "$AS3_RPM" "$rpm_file"
      fi
      local rpm_name size
      rpm_name="$(basename "$rpm_file")"
      size="$(wc -c < "$rpm_file")"
      curl -skf -u "$auth" -X POST \
        -H "Content-Type: application/octet-stream" \
        -H "Content-Range: 0-$((size - 1))/${size}" \
        --data-binary "@${rpm_file}" \
        "${base_url}/mgmt/shared/file-transfer/uploads/${rpm_name}" >/dev/null
      curl -skf -u "$auth" -X POST \
        -H "Content-Type: application/json" \
        -d "{\"operation\":\"INSTALL\",\"packageFilePath\":\"/var/config/rest/downloads/${rpm_name}\"}" \
        "${base_url}/mgmt/shared/iapp/package-management-tasks" >/dev/null
      sleep 10
      ok "AS3 RPM install task submitted."
    else
      warn "AS3 does not appear installed at /mgmt/shared/appsvcs/info. CIS requires AS3 >= 3.18 (pass --as3-rpm PATH|URL or install via TMUI)."
    fi
  fi

  # 2. Create partition (default: k8s)
  if curl -skf -u "$auth" "${base_url}/mgmt/tm/auth/partition/${BIGIP_PARTITION}" >/dev/null 2>&1; then
    ok "BIG-IP partition '${BIGIP_PARTITION}' already exists."
  else
    log "Creating BIG-IP partition '${BIGIP_PARTITION}'..."
    curl -skf -u "$auth" -X POST \
      -H "Content-Type: application/json" \
      -d "{\"name\":\"${BIGIP_PARTITION}\"}" \
      "${base_url}/mgmt/tm/auth/partition" >/dev/null
    ok "Created BIG-IP partition '${BIGIP_PARTITION}'."
  fi

  # 3. Create/update /Common/Proxy_Protocol_iRule and /Common/gatewaylink_irule
  upsert_irule() {
    local rule_name="$1"
    local tcl_body="$2"
    local payload
    payload="$(python3 -c 'import json,sys; print(json.dumps({"name": sys.argv[1], "partition": "Common", "apiAnonymous": sys.argv[2]}))' "$rule_name" "$tcl_body")"

    if curl -skf -u "$auth" "${base_url}/mgmt/tm/ltm/rule/~Common~${rule_name}" >/dev/null 2>&1; then
      curl -skf -u "$auth" -X PATCH -H "Content-Type: application/json" \
        -d "$payload" "${base_url}/mgmt/tm/ltm/rule/~Common~${rule_name}" >/dev/null
      ok "Updated iRule /Common/${rule_name}"
    else
      curl -skf -u "$auth" -X POST -H "Content-Type: application/json" \
        -d "$payload" "${base_url}/mgmt/tm/ltm/rule" >/dev/null
      ok "Created iRule /Common/${rule_name}"
    fi
  }

  local proxy_irule_tcl
  proxy_irule_tcl='when SERVER_CONNECTED {
    TCP::respond "PROXY TCP[IP::version] [IP::client_addr] [clientside {IP::local_addr}] [TCP::client_port] [clientside {TCP::local_port}]\r\n"
}'
  local gwlink_irule_tcl
  gwlink_irule_tcl='when HTTP_RESPONSE {
    HTTP::header insert "X-GatewayLink" "true"
}'

  upsert_irule "Proxy_Protocol_iRule" "$proxy_irule_tcl"
  upsert_irule "gatewaylink_irule" "$gwlink_irule_tcl"

  # 4. Verify /Common/clientssl and /Common/serverssl profiles exist
  for prof in clientssl serverssl; do
    if curl -skf -u "$auth" "${base_url}/mgmt/tm/ltm/profile/client-ssl/~Common~${prof}" >/dev/null 2>&1 || \
       curl -skf -u "$auth" "${base_url}/mgmt/tm/ltm/profile/server-ssl/~Common~${prof}" >/dev/null 2>&1; then
      ok "Verified BIG-IP TLS profile /Common/${prof}"
    else
      warn "BIG-IP TLS profile /Common/${prof} was not found."
    fi
  done

  # 5. Save BIG-IP sys config
  curl -skf -u "$auth" -X POST -H "Content-Type: application/json" \
    -d '{"command":"save"}' "${base_url}/mgmt/tm/sys/config" >/dev/null
  ok "Saved BIG-IP configuration."
}

if [[ "$SKIP_BIGIP" == "false" ]]; then
  configure_bigip
else
  warn "Skipping BIG-IP configuration (--skip-bigip)."
fi

# -----------------------------------------------------------------------------
# Phase 2: Install F5 BIG-IP CIS (k8s-bigip-ctlr)
# -----------------------------------------------------------------------------
deploy_cis() {
  log "Phase 2: Installing F5 BIG-IP CIS (${CIS_VERSION}) in namespace '${CIS_NAMESPACE}'..."
  kubectl apply --server-side --force-conflicts -f "https://raw.githubusercontent.com/F5Networks/k8s-bigip-ctlr/${CIS_VERSION}/docs/config_examples/customResourceDefinitions/customresourcedefinitions.yml"

  kubectl create namespace "${CIS_NAMESPACE}" --dry-run=client -o yaml | kubectl apply -f -
  kubectl create secret generic f5-bigip-ctlr-login -n "${CIS_NAMESPACE}" \
    --from-literal=username="${BIGIP_USER}" \
    --from-literal=password="${BIGIP_PASS}" \
    --dry-run=client -o yaml | kubectl apply -f -

  cat > "${WORK_DIR}/cis-values.yaml" <<EOF
bigip_login_secret: f5-bigip-ctlr-login
rbac:
  create: true
serviceAccount:
  create: true
  name: k8s-bigip-ctlr
namespace: ${CIS_NAMESPACE}

args:
  bigip_url: "https://${BIGIP_HOST}"
  bigip_partition: "${BIGIP_PARTITION}"
  custom_resource_mode: true
  pool_member_type: "${CIS_POOL_MEMBER_TYPE}"
  insecure: true
  log_level: "INFO"

image:
  user: f5networks
  repo: k8s-bigip-ctlr
  version: "${CIS_VERSION#v}"
EOF

  helm repo add f5-stable https://f5networks.github.io/charts/stable >/dev/null 2>&1 || true
  helm repo update f5-stable >/dev/null
  helm upgrade --install f5-cis f5-stable/f5-bigip-ctlr \
    --namespace "${CIS_NAMESPACE}" \
    -f "${WORK_DIR}/cis-values.yaml"
  ok "F5 BIG-IP CIS installed."
}

# -----------------------------------------------------------------------------
# Helper: Provision NGINX Plus Secrets (registry pull, JWT license, repo TLS)
# -----------------------------------------------------------------------------
ensure_nginx_plus_secrets() {
  local ns="$1"
  local license_secret_name="$2"
  local crt="${NGINX_SECRETS_DIR}/nginx-repo.crt"
  local key="${NGINX_SECRETS_DIR}/nginx-repo.key"
  local jwt="${NGINX_SECRETS_DIR}/nginx-repo.jwt"

  [[ -f "$crt" ]] || die "Missing NGINX Plus certificate: ${crt} (set --nginx-secrets-dir or NGINX_SECRETS_DIR)"
  [[ -f "$key" ]] || die "Missing NGINX Plus key: ${key} (set --nginx-secrets-dir or NGINX_SECRETS_DIR)"
  [[ -f "$jwt" ]] || die "Missing NGINX Plus JWT: ${jwt} (set --nginx-secrets-dir or NGINX_SECRETS_DIR)"

  local jwt_token
  jwt_token="$(tr -d '\r\n' < "$jwt")"
  [[ -n "$jwt_token" ]] || die "NGINX Plus JWT file is empty: ${jwt}"

  kubectl create secret docker-registry nginx-plus-registry-secret \
    --namespace "${ns}" \
    --docker-server=private-registry.nginx.com \
    --docker-username="${jwt_token}" \
    --docker-password=none \
    --dry-run=client -o yaml | kubectl apply -f -

  local tmp_jwt="${WORK_DIR}/license.jwt"
  printf '%s' "${jwt_token}" > "${tmp_jwt}"
  kubectl create secret generic "${license_secret_name}" \
    --namespace "${ns}" \
    --from-file=license.jwt="${tmp_jwt}" \
    --dry-run=client -o yaml | kubectl apply -f -
  rm -f "${tmp_jwt}"

  kubectl create secret tls nginx-repo-tls \
    --namespace "${ns}" \
    --cert="${crt}" \
    --key="${key}" \
    --dry-run=client -o yaml | kubectl apply -f -

  ok "Provisioned NGINX Plus secrets (nginx-plus-registry-secret, ${license_secret_name}, nginx-repo-tls) in '${ns}'."
}

# -----------------------------------------------------------------------------
# Phase 3: Install Legacy NGINX Ingress Controller (NIC) for Tickets 01-02
# -----------------------------------------------------------------------------
deploy_nic() {
  log "Phase 3: Installing legacy NGINX Ingress Controller (nic, NGINX Plus=${NGINX_PLUS}) in '${NIC_NAMESPACE}'..."
  kubectl create namespace "${NIC_NAMESPACE}" --dry-run=client -o yaml | kubectl apply -f -

  local nic_plus_args=()
  if [[ "$NGINX_PLUS" == "true" ]]; then
    ensure_nginx_plus_secrets "${NIC_NAMESPACE}" "license-token"
    nic_plus_args+=(
      --set controller.nginxplus=true
      --set controller.image.repository=private-registry.nginx.com/nginx-ic/nginx-plus-ingress
      --set 'controller.serviceAccount.imagePullSecretsNames={nginx-plus-registry-secret}'
      --set controller.mgmt.licenseTokenSecretName=license-token
    )
  fi

  helm upgrade --install nic oci://ghcr.io/nginx/charts/nginx-ingress \
    --namespace "${NIC_NAMESPACE}" \
    "${nic_plus_args[@]}" \
    --set controller.ingressClass.name="${NIC_INGRESS_CLASS}" \
    --set controller.service.type=NodePort \
    --set controller.service.externalTrafficPolicy=Local \
    --set controller.readyStatus.enable=true \
    --set controller.readyStatus.port=8081 \
    --set controller.readyStatus.initialDelaySeconds=5
  ok "Legacy NGINX Ingress Controller installed (IngressClass: ${NIC_INGRESS_CLASS}, NGINX Plus=${NGINX_PLUS})."
}

# -----------------------------------------------------------------------------
# Phase 4: Install Gateway API CRDs, GAIE CRDs & NGF (initial v2.8.0)
# -----------------------------------------------------------------------------
deploy_ngf() {
  log "Phase 4: Installing Gateway API Experimental CRDs, GAIE ${GAIE_VERSION} CRDs, and NGF ${NGF_INITIAL_VERSION} (NGINX Plus=${NGINX_PLUS})..."

  # k3s >= 1.37 pre-installs Gateway API standard CRDs with safe-upgrades ValidatingAdmissionPolicy,
  # which blocks installing NGF's experimental Gateway API CRDs unless removed first.
  kubectl delete validatingadmissionpolicybinding safe-upgrades.gateway.networking.k8s.io --ignore-not-found >/dev/null 2>&1 || true
  kubectl delete validatingadmissionpolicy safe-upgrades.gateway.networking.k8s.io --ignore-not-found >/dev/null 2>&1 || true

  kubectl kustomize "https://github.com/nginx/nginx-gateway-fabric/config/crd/gateway-api/experimental?ref=${NGF_INITIAL_VERSION}" \
    | kubectl apply --server-side --force-conflicts -f -

  kubectl apply --server-side --force-conflicts -f "https://github.com/kubernetes-sigs/gateway-api-inference-extension/releases/download/${GAIE_VERSION}/manifests.yaml"

  kubectl create namespace "${NGF_NAMESPACE}" --dry-run=client -o yaml | kubectl apply -f -

  cat > "${WORK_DIR}/ngf-values.yaml" <<EOF
nginxGateway:
  gatewayClassName: nginx
  gwAPIExperimentalFeatures:
    enable: true
  gwAPIInferenceExtension:
    enable: true
  externalLoadBalancer:
    enable: true
  snippets:
    enable: true
  replicaCount: 1
EOF

  if [[ "$NGINX_PLUS" == "true" ]]; then
    ensure_nginx_plus_secrets "${NGF_NAMESPACE}" "nplus-license"
    cat >> "${WORK_DIR}/ngf-values.yaml" <<EOF
nginx:
  plus: true
  image:
    repository: private-registry.nginx.com/nginx-gateway-fabric/nginx-plus
  imagePullSecrets:
    - nginx-plus-registry-secret
  usage:
    secretName: nplus-license
EOF
  fi

  helm upgrade --install ngf oci://ghcr.io/nginx/charts/nginx-gateway-fabric \
    --create-namespace \
    --namespace "${NGF_NAMESPACE}" \
    --version "${NGF_INITIAL_VERSION#v}" \
    -f "${WORK_DIR}/ngf-values.yaml"

  ok "NGF ${NGF_INITIAL_VERSION} installed in '${NGF_NAMESPACE}' (NGINX Plus=${NGINX_PLUS}, replicaCount=1 for Ticket 06)."
}

# -----------------------------------------------------------------------------
# Phase 5: Provision Namespaces, Labels & TLS Certificates
# -----------------------------------------------------------------------------
provision_namespaces_and_certs() {
  log "Phase 5: Creating lab namespaces, labels, and TLS secrets/ConfigMaps..."

  cat <<EOF | kubectl apply -f -
apiVersion: v1
kind: Namespace
metadata:
  name: ${RAG_NAMESPACE}
  labels:
    gateway-access: "approved"
---
apiVersion: v1
kind: Namespace
metadata:
  name: ${LEGACY_NAMESPACE}
---
apiVersion: v1
kind: Namespace
metadata:
  name: ${UNTRUSTED_NAMESPACE}
---
apiVersion: v1
kind: Namespace
metadata:
  name: ${STAGING_NAMESPACE}
  labels:
    gateway-access: "approved"
---
apiVersion: v1
kind: Namespace
metadata:
  name: ${SHARED_NAMESPACE}
EOF

  local cert_dir="${WORK_DIR}/certs"
  mkdir -p "${cert_dir}"

  # Edge TLS cert (CN=${RAG_HOST})
  openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
    -keyout "${cert_dir}/edge.key" -out "${cert_dir}/edge.crt" \
    -subj "/CN=${RAG_HOST}" \
    -addext "subjectAltName=DNS:${RAG_HOST}" 2>/dev/null

  kubectl create secret tls rag-edge-tls -n "${NGF_NAMESPACE}" \
    --cert="${cert_dir}/edge.crt" --key="${cert_dir}/edge.key" \
    --dry-run=client -o yaml | kubectl apply -f -
  kubectl create secret tls rag-edge-tls -n "${RAG_NAMESPACE}" \
    --cert="${cert_dir}/edge.crt" --key="${cert_dir}/edge.key" \
    --dry-run=client -o yaml | kubectl apply -f -

  # Backend CA + server cert (Ticket 05 BackendTLSPolicy)
  local backend_fqdn="rag-backend.${RAG_NAMESPACE}.svc.cluster.local"
  openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
    -keyout "${cert_dir}/ca.key" -out "${cert_dir}/ca.crt" \
    -subj "/CN=AppWorld-Lab5-CA" 2>/dev/null
  openssl req -newkey rsa:2048 -nodes \
    -keyout "${cert_dir}/backend.key" -out "${cert_dir}/backend.csr" \
    -subj "/CN=${backend_fqdn}" 2>/dev/null
  printf 'subjectAltName=DNS:%s\n' "${backend_fqdn}" > "${cert_dir}/backend.ext"
  openssl x509 -req -in "${cert_dir}/backend.csr" \
    -CA "${cert_dir}/ca.crt" -CAkey "${cert_dir}/ca.key" -CAcreateserial \
    -out "${cert_dir}/backend.crt" -days 365 \
    -extfile "${cert_dir}/backend.ext" 2>/dev/null

  kubectl create secret tls rag-backend-tls -n "${RAG_NAMESPACE}" \
    --cert="${cert_dir}/backend.crt" --key="${cert_dir}/backend.key" \
    --dry-run=client -o yaml | kubectl apply -f -
  kubectl create configmap rag-backend-ca -n "${RAG_NAMESPACE}" \
    --from-file=ca.crt="${cert_dir}/ca.crt" \
    --dry-run=client -o yaml | kubectl apply -f -

  ok "Namespaces and TLS Secrets/ConfigMaps provisioned."
}

# -----------------------------------------------------------------------------
# Phase 6: Deploy Lab Workloads (7 RAG/Backend Services + GAIE vLLM Simulator)
# -----------------------------------------------------------------------------
deploy_workloads() {
  log "Phase 6: Deploying Lab 5 RAG/backend microservices and GAIE vLLM simulator..."

  cat <<EOF | kubectl apply -f -
# 1. rag-web:80 (/rag/, /rag/health, /rag/whoami)
apiVersion: v1
kind: ConfigMap
metadata:
  name: rag-web-nginx-conf
  namespace: ${RAG_NAMESPACE}
data:
  default.conf: |
    server {
      listen 80;
      default_type application/json;
      location = /rag/ {
        return 200 '{"service":"rag-web","status":"ok","path":"/rag/"}\n';
      }
      location = /rag/health {
        return 200 '{"service":"rag-web","status":"healthy"}\n';
      }
      location = /rag/whoami {
        return 200 '{"host":"\$http_host","x_forwarded_for":"\$http_x_forwarded_for","x_real_ip":"\$http_x_real_ip","remote_addr":"\$remote_addr"}\n';
      }
      location / {
        return 200 '{"service":"rag-web","status":"ok"}\n';
      }
    }
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: rag-web
  namespace: ${RAG_NAMESPACE}
spec:
  replicas: 1
  selector:
    matchLabels: { app: rag-web }
  template:
    metadata:
      labels: { app: rag-web }
    spec:
      containers:
        - name: nginx
          image: nginx:1.27-alpine
          ports: [{ containerPort: 80 }]
          volumeMounts:
            - name: conf
              mountPath: /etc/nginx/conf.d
      volumes:
        - name: conf
          configMap: { name: rag-web-nginx-conf }
---
apiVersion: v1
kind: Service
metadata:
  name: rag-web
  namespace: ${RAG_NAMESPACE}
spec:
  selector: { app: rag-web }
  ports: [{ port: 80, targetPort: 80 }]
---
# 2a. rag-api-v1:80 (/api/v1/query -> X-App-Version: v1)
apiVersion: v1
kind: ConfigMap
metadata:
  name: rag-api-v1-conf
  namespace: ${RAG_NAMESPACE}
data:
  default.conf: |
    server {
      listen 80;
      default_type application/json;
      add_header X-App-Version "v1" always;
      location /api/v1/query {
        return 200 '{"service":"rag-api","version":"v1","status":"ok"}\n';
      }
      location / {
        return 200 '{"service":"rag-api","version":"v1"}\n';
      }
    }
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: rag-api-v1
  namespace: ${RAG_NAMESPACE}
spec:
  replicas: 1
  selector:
    matchLabels: { app: rag-api-v1 }
  template:
    metadata:
      labels: { app: rag-api-v1 }
    spec:
      containers:
        - name: nginx
          image: nginx:1.27-alpine
          ports: [{ containerPort: 80 }]
          volumeMounts:
            - name: conf
              mountPath: /etc/nginx/conf.d
      volumes:
        - name: conf
          configMap: { name: rag-api-v1-conf }
---
apiVersion: v1
kind: Service
metadata:
  name: rag-api-v1
  namespace: ${RAG_NAMESPACE}
spec:
  selector: { app: rag-api-v1 }
  ports: [{ port: 80, targetPort: 80 }]
---
# 2b. rag-api-v2:80 (/api/v1/query -> X-App-Version: v2)
apiVersion: v1
kind: ConfigMap
metadata:
  name: rag-api-v2-conf
  namespace: ${RAG_NAMESPACE}
data:
  default.conf: |
    server {
      listen 80;
      default_type application/json;
      add_header X-App-Version "v2" always;
      location /api/v1/query {
        return 200 '{"service":"rag-api","version":"v2","status":"ok"}\n';
      }
      location / {
        return 200 '{"service":"rag-api","version":"v2"}\n';
      }
    }
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: rag-api-v2
  namespace: ${RAG_NAMESPACE}
spec:
  replicas: 1
  selector:
    matchLabels: { app: rag-api-v2 }
  template:
    metadata:
      labels: { app: rag-api-v2 }
    spec:
      containers:
        - name: nginx
          image: nginx:1.27-alpine
          ports: [{ containerPort: 80 }]
          volumeMounts:
            - name: conf
              mountPath: /etc/nginx/conf.d
      volumes:
        - name: conf
          configMap: { name: rag-api-v2-conf }
---
apiVersion: v1
kind: Service
metadata:
  name: rag-api-v2
  namespace: ${RAG_NAMESPACE}
spec:
  selector: { app: rag-api-v2 }
  ports: [{ port: 80, targetPort: 80 }]
---
# 3. rag-backend:443 (HTTPS using rag-backend-tls -> /admin/reindex, /rag/)
apiVersion: v1
kind: ConfigMap
metadata:
  name: rag-backend-conf
  namespace: ${RAG_NAMESPACE}
data:
  default.conf: |
    server {
      listen 443 ssl;
      ssl_certificate /etc/nginx/certs/tls.crt;
      ssl_certificate_key /etc/nginx/certs/tls.key;
      default_type application/json;
      location /admin/reindex {
        return 200 '{"service":"rag-backend","endpoint":"/admin/reindex","status":"reindexed"}\n';
      }
      location /rag/ {
        return 200 '{"service":"rag-backend","tls":"ok"}\n';
      }
      location / {
        return 200 '{"service":"rag-backend","status":"ok"}\n';
      }
    }
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: rag-backend
  namespace: ${RAG_NAMESPACE}
spec:
  replicas: 1
  selector:
    matchLabels: { app: rag-backend }
  template:
    metadata:
      labels: { app: rag-backend }
    spec:
      containers:
        - name: nginx
          image: nginx:1.27-alpine
          ports: [{ containerPort: 443 }]
          volumeMounts:
            - name: conf
              mountPath: /etc/nginx/conf.d
            - name: certs
              mountPath: /etc/nginx/certs
              readOnly: true
      volumes:
        - name: conf
          configMap: { name: rag-backend-conf }
        - name: certs
          secret: { secretName: rag-backend-tls }
---
apiVersion: v1
kind: Service
metadata:
  name: rag-backend
  namespace: ${RAG_NAMESPACE}
spec:
  selector: { app: rag-backend }
  ports: [{ port: 443, targetPort: 443 }]
---
# 4. rag-stream:80 (SSE >65s stream + /v1/models/internal)
apiVersion: v1
kind: ConfigMap
metadata:
  name: rag-stream-app
  namespace: ${RAG_NAMESPACE}
data:
  server.py: |
    import json, time
    from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            if self.path.startswith("/api/v1/stream"):
                self.send_response(200)
                self.send_header("Content-Type", "text/event-stream")
                self.send_header("Cache-Control", "no-cache")
                self.send_header("X-Accel-Buffering", "no")
                self.end_headers()
                for i in range(1, 71):
                    msg = f"data: {json.dumps({'token': i, 'chunk': f'tok_{i}'})}\n\n"
                    try:
                        self.wfile.write(msg.encode("utf-8"))
                        self.wfile.flush()
                    except BrokenPipeError:
                        break
                    time.sleep(1)
            elif self.path.startswith("/v1/models/internal"):
                body = json.dumps({"models": ["qwen3-32b-internal"], "scope": "internal-only"}).encode()
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)
            else:
                body = b'{"service":"rag-stream","status":"ok"}\n'
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

        def log_message(self, fmt, *args):
            print(f"[rag-stream] {self.address_string()} - {fmt % args}", flush=True)

    ThreadingHTTPServer(("0.0.0.0", 80), Handler).serve_forever()
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: rag-stream
  namespace: ${RAG_NAMESPACE}
spec:
  replicas: 1
  selector:
    matchLabels: { app: rag-stream }
  template:
    metadata:
      labels: { app: rag-stream }
    spec:
      containers:
        - name: sse
          image: python:3.12-alpine
          command: ["python3", "/app/server.py"]
          ports: [{ containerPort: 80 }]
          volumeMounts:
            - name: app
              mountPath: /app
      volumes:
        - name: app
          configMap: { name: rag-stream-app }
---
apiVersion: v1
kind: Service
metadata:
  name: rag-stream
  namespace: ${RAG_NAMESPACE}
spec:
  selector: { app: rag-stream }
  ports: [{ port: 80, targetPort: 80 }]
---
# 5. legacy-web/legacy-web-svc:80 (competing /rag/health for Ticket 01)
apiVersion: v1
kind: ConfigMap
metadata:
  name: legacy-web-conf
  namespace: ${LEGACY_NAMESPACE}
data:
  default.conf: |
    server {
      listen 80;
      default_type application/json;
      location /rag/health {
        return 200 '{"service":"legacy-web-svc","status":"legacy-conflict"}\n';
      }
      location / {
        return 200 '{"service":"legacy-web-svc"}\n';
      }
    }
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: legacy-web-app
  namespace: ${LEGACY_NAMESPACE}
spec:
  replicas: 1
  selector:
    matchLabels: { app: legacy-web-app }
  template:
    metadata:
      labels: { app: legacy-web-app }
    spec:
      containers:
        - name: nginx
          image: nginx:1.27-alpine
          ports: [{ containerPort: 80 }]
          volumeMounts:
            - name: conf
              mountPath: /etc/nginx/conf.d
      volumes:
        - name: conf
          configMap: { name: legacy-web-conf }
---
apiVersion: v1
kind: Service
metadata:
  name: legacy-web-svc
  namespace: ${LEGACY_NAMESPACE}
spec:
  selector: { app: legacy-web-app }
  ports: [{ port: 80, targetPort: 80 }]
---
# 6. rag-shared/vector-svc:80 (Ticket 08 cross-namespace ReferenceGrant target)
apiVersion: v1
kind: ConfigMap
metadata:
  name: vector-svc-conf
  namespace: ${SHARED_NAMESPACE}
data:
  default.conf: |
    server {
      listen 80;
      default_type application/json;
      location /vector {
        return 200 '{"service":"vector-svc","namespace":"${SHARED_NAMESPACE}","status":"ok"}\n';
      }
      location / {
        return 200 '{"service":"vector-svc","status":"ok"}\n';
      }
    }
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: vector-svc
  namespace: ${SHARED_NAMESPACE}
spec:
  replicas: 1
  selector:
    matchLabels: { app: vector-svc }
  template:
    metadata:
      labels: { app: vector-svc }
    spec:
      containers:
        - name: nginx
          image: nginx:1.27-alpine
          ports: [{ containerPort: 80 }]
          volumeMounts:
            - name: conf
              mountPath: /etc/nginx/conf.d
      volumes:
        - name: conf
          configMap: { name: vector-svc-conf }
---
apiVersion: v1
kind: Service
metadata:
  name: vector-svc
  namespace: ${SHARED_NAMESPACE}
spec:
  selector: { app: vector-svc }
  ports: [{ port: 80, targetPort: 80 }]
EOF

  log "Deploying GAIE vLLM simulator pool, hot pod, baseline service, and InferencePool (${GAIE_VERSION})..."
  kubectl apply -n "${RAG_NAMESPACE}" -f "https://raw.githubusercontent.com/kubernetes-sigs/gateway-api-inference-extension/refs/tags/${GAIE_VERSION}/config/manifests/vllm/sim-deployment.yaml"
  kubectl apply -n "${RAG_NAMESPACE}" -f "https://raw.githubusercontent.com/f5windswept/nginx-gateway-fabric-inference-lab/main/4.sim-hot-pod.yaml"
  kubectl apply -n "${RAG_NAMESPACE}" -f "https://raw.githubusercontent.com/f5windswept/nginx-gateway-fabric-inference-lab/main/2.service-baseline.yaml"

  helm upgrade --install vllm-qwen3-32b \
    oci://registry.k8s.io/gateway-api-inference-extension/charts/inferencepool \
    --namespace "${RAG_NAMESPACE}" \
    --version "${GAIE_VERSION}" \
    -f "https://raw.githubusercontent.com/f5windswept/nginx-gateway-fabric-inference-lab/main/values/epp-default.yaml"

  ok "All Lab 5 workloads deployed."
}

# -----------------------------------------------------------------------------
# Phase 7: Seed Ticket 01 Broken Baseline (Intentional Sprawl + Broken VS)
# -----------------------------------------------------------------------------
seed_ticket01_baseline() {
  log "Phase 7: Seeding Ticket 01 broken baseline (conflicting Ingresses + broken VirtualServer)..."

  cat <<EOF | kubectl apply -f -
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: rag-ingress
  namespace: ${RAG_NAMESPACE}
spec:
  ingressClassName: ${NIC_INGRESS_CLASS}
  rules:
    - host: ${RAG_HOST}
      http:
        paths:
          - path: /rag
            pathType: Prefix
            backend:
              service:
                name: rag-web
                port:
                  number: 80
---
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: legacy-ingress
  namespace: ${LEGACY_NAMESPACE}
spec:
  ingressClassName: ${NIC_INGRESS_CLASS}
  rules:
    - host: ${RAG_HOST}
      http:
        paths:
          - path: /rag/health
            pathType: Prefix
            backend:
              service:
                name: legacy-web-svc
                port:
                  number: 80
---
# Intentionally broken CIS VirtualServer for Ticket 01 troubleshooting:
# - wrong servicePort (8080 instead of 80)
# - wrong health monitor path (/healthz-broken instead of /nginx-ready)
# - missing tlsProfileName and httpTraffic: redirect
apiVersion: cis.f5.com/v1
kind: VirtualServer
metadata:
  name: rag-legacy-vs
  namespace: ${RAG_NAMESPACE}
  labels:
    f5cr: "true"
spec:
  host: ${RAG_HOST}
  virtualServerAddress: "${BIGIP_VIP}"
  virtualServerHTTPPort: 80
  pools:
    - path: /
      service: nic-nginx-ingress-controller
      serviceNamespace: ${NIC_NAMESPACE}
      servicePort: 8080
      monitor:
        type: http
        send: "GET /healthz-broken HTTP/1.1\r\nHost: localhost\r\n\r\n"
        recv: "200"
        interval: 5
        timeout: 16
EOF

  ok "Ticket 01 broken baseline applied."
}

# -----------------------------------------------------------------------------
# Phase 8: Stage Ticket 06 & Ticket 08 Jump-Host Assets
# -----------------------------------------------------------------------------
stage_jumphost_assets() {
  log "Phase 8: Staging Ticket 06 & Ticket 08 jump-host assets..."

  # --- Ticket 06 assets ---
  local t06_dir="${HOME}/ticket06-cve-upgrade"
  mkdir -p "${t06_dir}/charts"

  cat > "${t06_dir}/pdb-ngf.yaml" <<EOF
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: ngf-pdb
  namespace: ${NGF_NAMESPACE}
spec:
  minAvailable: 1
  selector:
    matchLabels:
      app.kubernetes.io/name: nginx-gateway-fabric
EOF

  cat > "${t06_dir}/traffic-loop.sh" <<EOF
#!/usr/bin/env bash
# Continuous synthetic health check during Ticket 06 rolling upgrade
VIP="\${1:-${BIGIP_VIP}}"
HOST="\${2:-${RAG_HOST}}"
echo "Sending synthetic traffic to https://\${VIP}/rag/health (Host: \${HOST})... Ctrl+C to stop."
while true; do
  code=\$(curl -sk --resolve "\${HOST}:443:\${VIP}" -o /dev/null -w "%{http_code}" "https://\${HOST}/rag/health" || echo "000")
  printf '%s status=%s\n' "\$(date +%H:%M:%S)" "\$code"
  sleep 0.2
done
EOF
  chmod +x "${t06_dir}/traffic-loop.sh"

  cat > "${t06_dir}/cve-probe.sh" <<EOF
#!/usr/bin/env bash
# Simulated post-Mythos HTTP/2 / malformed header CVE verification probe
VIP="\${1:-${BIGIP_VIP}}"
HOST="\${2:-${RAG_HOST}}"
echo "Checking NGF pod versions in namespace ${NGF_NAMESPACE}..."
kubectl get pods -n "${NGF_NAMESPACE}" -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{range .spec.containers[*]}{.image}{" "}{end}{"\n"}{end}'
echo "Sending simulated malformed header probe to https://\${HOST} (\${VIP})..."
curl -sk --http2 --resolve "\${HOST}:443:\${VIP}" -H "X-Mythos-Probe: malformed-frame-sim" -o /dev/null -w "Probe HTTP status: %{http_code}\n" "https://\${HOST}/rag/health"
EOF
  chmod +x "${t06_dir}/cve-probe.sh"

  log "Pre-caching patched NGF chart (${NGF_PATCHED_VERSION}) in ${t06_dir}/charts..."
  helm pull oci://ghcr.io/nginx/charts/nginx-gateway-fabric \
    --version "${NGF_PATCHED_VERSION#v}" \
    -d "${t06_dir}/charts" >/dev/null 2>&1 || warn "Could not pre-pull NGF ${NGF_PATCHED_VERSION} chart (will pull live during Ticket 06)."

  # --- Ticket 08 GitOps Policy-as-Code Workspace ---
  local t08_dir="${HOME}/gitops-gateway-guardrails"
  mkdir -p "${t08_dir}/pr-418" "${t08_dir}/fixtures/negative"

  cat > "${t08_dir}/pr-418/httproute-staging.yaml" <<EOF
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: staging-vector-route
  namespace: ${STAGING_NAMESPACE}
spec:
  parentRefs:
    - name: rag-gateway
      namespace: ${NGF_NAMESPACE}
  hostnames:
    - "*"
  rules:
    - matches:
        - path:
            type: PathPrefix
            value: /vector
      backendRefs:
        - name: vector-svc
          namespace: ${SHARED_NAMESPACE}
          port: 80
EOF

  cat > "${t08_dir}/pr-418/gateway-override.yaml" <<EOF
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: staging-insecure-gateway
  namespace: ${STAGING_NAMESPACE}
spec:
  gatewayClassName: unapproved-legacy-gw
  listeners:
    - name: insecure-http
      port: 80
      protocol: HTTP
      hostname: "*"
EOF

  cat > "${t08_dir}/fixtures/negative/wildcard-host.yaml" <<EOF
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: neg-wildcard
  namespace: ${STAGING_NAMESPACE}
spec:
  hostnames: ["*"]
  rules: []
EOF

  cat > "${t08_dir}/fixtures/negative/bad-gatewayclass.yaml" <<EOF
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: neg-bad-gwclass
  namespace: ${NGF_NAMESPACE}
spec:
  gatewayClassName: unauthorized-class
  listeners:
    - name: https
      port: 443
      protocol: HTTPS
EOF

  cat > "${t08_dir}/fixtures/negative/unencrypted-listener.yaml" <<EOF
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: neg-http-listener
  namespace: ${NGF_NAMESPACE}
spec:
  gatewayClassName: nginx
  listeners:
    - name: http
      port: 80
      protocol: HTTP
EOF

  cat > "${t08_dir}/fixtures/negative/missing-referencegrant.yaml" <<EOF
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: neg-missing-refgrant
  namespace: ${STAGING_NAMESPACE}
spec:
  hostnames: ["${RAG_HOST}"]
  rules:
    - backendRefs:
        - name: vector-svc
          namespace: ${SHARED_NAMESPACE}
          port: 80
EOF

  cat > "${t08_dir}/validate-policies.py" <<'PYEOF'
#!/usr/bin/env python3
"""Policy-as-code guardrail validator for Lab 5 Ticket 08."""
import glob
import os
import sys
import yaml

ALLOWED_GATEWAY_CLASS = "nginx"


def load_docs(paths):
    docs = []
    for path in paths:
        with open(path, "r", encoding="utf-8") as fh:
            for doc in yaml.safe_load_all(fh):
                if isinstance(doc, dict) and doc.get("kind"):
                    docs.append((path, doc))
    return docs


def check_docs(docs):
    errors = []
    grants = []
    for path, doc in docs:
        if doc.get("kind") == "ReferenceGrant":
            ns = doc.get("metadata", {}).get("namespace", "")
            spec = doc.get("spec", {})
            grants.append((ns, spec.get("from", []), spec.get("to", [])))

    for path, doc in docs:
        kind = doc.get("kind")
        meta = doc.get("metadata", {})
        name = meta.get("name", "<unnamed>")
        ns = meta.get("namespace", "default")
        spec = doc.get("spec", {})

        if kind == "Gateway":
            gw_class = spec.get("gatewayClassName")
            if gw_class != ALLOWED_GATEWAY_CLASS:
                errors.append(f"{path} ({kind}/{name}): unapproved gatewayClassName '{gw_class}' (must be '{ALLOWED_GATEWAY_CLASS}')")
            for lst in spec.get("listeners", []):
                if lst.get("hostname") == "*":
                    errors.append(f"{path} ({kind}/{name}): wildcard listener hostname '*' forbidden")
                if lst.get("protocol") != "HTTPS" or not lst.get("tls"):
                    errors.append(f"{path} ({kind}/{name}): listener '{lst.get('name')}' must enforce HTTPS with TLS")

        elif kind == "HTTPRoute":
            for h in spec.get("hostnames", []):
                if "*" in str(h):
                    errors.append(f"{path} ({kind}/{name}): wildcard hostname '{h}' forbidden")
            for rule in spec.get("rules", []):
                for bref in rule.get("backendRefs", []):
                    target_ns = bref.get("namespace")
                    target_name = bref.get("name")
                    target_kind = bref.get("kind", "Service")
                    if target_ns and target_ns != ns:
                        permitted = False
                        for g_ns, g_from, g_to in grants:
                            if g_ns != target_ns:
                                continue
                            from_ok = any(f.get("kind") == "HTTPRoute" and f.get("namespace") == ns for f in g_from)
                            to_ok = any(t.get("kind") == target_kind and (not t.get("name") or t.get("name") == target_name) for t in g_to)
                            if from_ok and to_ok:
                                permitted = True
                                break
                        if not permitted:
                            errors.append(f"{path} ({kind}/{name}): cross-namespace backendRef {target_ns}/{target_name} lacks matching ReferenceGrant in '{target_ns}'")
    return errors


def main():
    targets = sys.argv[1:]
    if not targets:
        base = os.path.dirname(os.path.abspath(__file__))
        neg_files = sorted(glob.glob(os.path.join(base, "fixtures", "negative", "*.yaml")))
        print("=== Checking negative fixtures (must all fail) ===")
        neg_ok = True
        for nf in neg_files:
            errs = check_docs(load_docs([nf]))
            if errs:
                print(f"[PASS-NEG] {os.path.basename(nf)} rejected: {errs[0]}")
            else:
                print(f"[FAIL-NEG] {os.path.basename(nf)} unexpectedly passed!")
                neg_ok = False

        pr_files = sorted(glob.glob(os.path.join(base, "pr-418", "*.yaml")))
        print("\n=== Checking pr-418 manifests ===")
        errs = check_docs(load_docs(pr_files))
        for e in errs:
            print(f"[VIOLATION] {e}")
        if not errs and neg_ok:
            print("[PASS] All policies satisfied and negative fixtures fail as expected.")
            return 0
        return 1

    files = []
    for t in targets:
        if os.path.isdir(t):
            files.extend(sorted(glob.glob(os.path.join(t, "*.yaml"))))
        else:
            files.append(t)
    errs = check_docs(load_docs(files))
    for e in errs:
        print(f"[VIOLATION] {e}")
    if errs:
        return 1
    print("[PASS] All checked manifests comply with policy-as-code guardrails.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
PYEOF
  chmod +x "${t08_dir}/validate-policies.py"

  ok "Jump-host assets staged at ${t06_dir} and ${t08_dir}."
}

# -----------------------------------------------------------------------------
# Phase 9: Optional Framework Portal Setup
# -----------------------------------------------------------------------------
setup_portal() {
  if [[ "$WITH_PORTAL" == "true" ]]; then
    log "Phase 9: Starting Lab 5 verification server (port ${VERIFIER_PORT}) and lab portal (port ${LAB_PORT})..."
    if [[ -f "${SCRIPT_DIR}/lab05-verifier.py" ]]; then
      if [[ -f "${WORK_DIR}/lab-verifier.pid" ]]; then
        old_vpid="$(cat "${WORK_DIR}/lab-verifier.pid" 2>/dev/null || true)"
        [[ -n "$old_vpid" ]] && kill "$old_vpid" 2>/dev/null || true
      fi
      pkill -f "lab05-verifier\.py" 2>/dev/null || true
      export BIGIP_HOST BIGIP_VIP BIGIP_USER BIGIP_PASS BIGIP_PARTITION \
        RAG_HOST RAG_NAMESPACE NGF_NAMESPACE NIC_NAMESPACE CIS_NAMESPACE \
        LEGACY_NAMESPACE UNTRUSTED_NAMESPACE STAGING_NAMESPACE SHARED_NAMESPACE \
        NGF_PATCHED_VERSION VERIFIER_PORT
      nohup python3 "${SCRIPT_DIR}/lab05-verifier.py" </dev/null > "${WORK_DIR}/lab-verifier.log" 2>&1 &
      echo $! > "${WORK_DIR}/lab-verifier.pid"
      ok "Lab 5 verifier started on http://127.0.0.1:${VERIFIER_PORT} (log: ${WORK_DIR}/lab-verifier.log)"
    else
      warn "lab05-verifier.py not found at ${SCRIPT_DIR}/lab05-verifier.py — skipping verifier launch."
    fi

    (
      cd "${FRAMEWORK_DIR}"
      if [[ ! -d "${FRAMEWORK_DIR}/cli/node_modules" ]]; then
        npm install --prefix cli
      fi
      if [[ ! -d "${FRAMEWORK_DIR}/engine/node_modules" ]]; then
        npm install --prefix engine
      fi
      node cli/bin/labctl.js validate --dir "${LAB_DIR}"
      nohup node cli/bin/labctl.js serve --no-docker --dir "${LAB_DIR}" --port "${LAB_PORT}" > "${WORK_DIR}/lab-portal.log" 2>&1 &
      echo $! > "${WORK_DIR}/lab-portal.pid"
    )
    ok "Lab portal started on http://localhost:${LAB_PORT} (log: ${WORK_DIR}/lab-portal.log)"
  else
    log "Phase 9: Skipping portal launch (pass --with-portal to auto-start verifier:${VERIFIER_PORT} and portal:${LAB_PORT})."
  fi
}

# -----------------------------------------------------------------------------
# Execute deployment pipeline
# -----------------------------------------------------------------------------
deploy_cis
deploy_nic
deploy_ngf
provision_namespaces_and_certs
deploy_workloads
seed_ticket01_baseline
stage_jumphost_assets
setup_portal

cat <<EOF

===============================================================================
Lab 5 Deployment Complete
===============================================================================
Cluster & Controllers (K8s host: ${K8S_HOST}, kubeconfig: ${KUBECONFIG:-${HOME}/.kube/config}):
  - CIS (${CIS_VERSION})        -> namespace: ${CIS_NAMESPACE} (BIG-IP: ${BIGIP_HOST}, partition: ${BIGIP_PARTITION})
  - Legacy NIC (${NIC_INGRESS_CLASS}) -> namespace: ${NIC_NAMESPACE}
  - NGF (${NGF_INITIAL_VERSION})        -> namespace: ${NGF_NAMESPACE} (replicaCount=1)
  - GAIE (${GAIE_VERSION})       -> namespace: ${RAG_NAMESPACE} (vllm-qwen3-32b + hot pod + EPP)

Seeded Lab State:
  - Ticket 01 broken baseline applied (conflicting Ingresses + broken VirtualServer)
  - Ticket 06 assets: ${HOME}/ticket06-cve-upgrade
  - Ticket 08 assets: ${HOME}/gitops-gateway-guardrails

Verify Cluster Pods:
  kubectl get pods -A

Start Lab Verifier & Portal Manually (if not started with --with-portal):
  nohup python3 "${SCRIPT_DIR}/lab05-verifier.py" > "${WORK_DIR}/lab-verifier.log" 2>&1 &
  cd "${FRAMEWORK_DIR}"
  npm run install:all   # first time only
  node cli/bin/labctl.js serve --no-docker --dir "${LAB_DIR}" --port ${LAB_PORT}
===============================================================================
EOF
