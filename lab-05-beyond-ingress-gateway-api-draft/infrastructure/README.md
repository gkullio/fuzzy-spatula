# Lab 5 Ubuntu Deployment Automation

This directory contains the infrastructure blueprint ([`infrastructure.md`](infrastructure.md)) and automated Ubuntu bootstrap script ([`deploy-lab05.sh`](deploy-lab05.sh)) for **AppWorld FY27 Lab 5**.

## Two-Ubuntu + BIG-IP Topology

By default, `deploy-lab05.sh` runs from the **Jump Host / Lab Runner** Ubuntu instance and provisions Kubernetes (`k3s`) + workloads on the dedicated **Ubuntu App / K8s Host** (`k8s_host: 10.1.1.6`), configuring BIG-IP (`bigip_host: 10.1.1.4`) via iControl REST:

1. **Local Jump Host (where you run `deploy-lab05.sh`):** Installs `kubectl`, `helm`, `sshpass`, `python3-yaml`, and `node`; fetches kubeconfig from `10.1.1.6` into `~/.kube/config`; stages Ticket 06/08 assets; maps `rag_host` → `bigip_vip` in `/etc/hosts`; optionally starts `labctl serve`.
2. **Remote Ubuntu K8s/App Host (`10.1.1.6`, `ubuntu` / `HelloUDF`):** Installs single-node `k3s` (`--disable=traefik --tls-san=10.1.1.6`) over SSH and hosts CIS, NIC, NGF, and all RAG/GAIE workloads.
3. **BIG-IP VE (`10.1.1.4`):** Configured over iControl REST (`k8s` partition, `Proxy_Protocol_iRule`, `gatewaylink_irule`, TLS profile checks).

## Quick Start (Inside the Ubuntu Jump Host)

```bash
cd f5-aw-lab-framework/labs/lab-05-beyond-ingress-gateway-api/infrastructure
chmod +x deploy-lab05.sh

# Preview resolved settings from ../dev-context.yaml
./deploy-lab05.sh --dry-run

# Run full deployment (provisions k3s on 10.1.1.6, BIG-IP, CIS, NIC, NGF v2.8.0, workloads, Ticket 01 baseline, Ticket 06/08 assets)
./deploy-lab05.sh

# Or deploy and also start the lab portal on LAB_PORT
./deploy-lab05.sh --with-portal
```

## Variables (`../dev-context.yaml`)

`deploy-lab05.sh` automatically reads top-level variables from [`../dev-context.yaml`](../dev-context.yaml) and maps them to uppercase environment variables. Any already-exported shell environment variable takes precedence:

| `dev-context.yaml` key | Env override | Default | Purpose |
|---|---|---|---|
| `bigip_host` | `BIGIP_HOST` | `10.1.1.4` | BIG-IP management IP (iControl REST & CIS) |
| `bigip_vip` | `BIGIP_VIP` | `10.1.20.50` | BIG-IP External VIP (`VirtualServer` & `/etc/hosts`) |
| `bigip_user` | `BIGIP_USER` | `admin` | BIG-IP admin username |
| `bigip_pass` | `BIGIP_PASS` | `admin` | BIG-IP admin password |
| `bigip_partition` | `BIGIP_PARTITION` | `k8s` | BIG-IP AS3/CIS partition |
| `k8s_host` | `K8S_HOST` | `10.1.1.6` | Remote `App-Backend` Ubuntu host management IP (never `localhost`/`k3s-jumphost`) |
| `k8s_user` | `K8S_USER` | `ubuntu` | SSH username for the remote Ubuntu K8s/App host |
| `k8s_pass` | `K8S_PASS` | `HelloUDF` | SSH / sudo password for the remote Ubuntu K8s/App host |
| `k8s_node_ip` | `K8S_NODE_IP` | `10.1.10.100` | Data-plane IP pinned via `k3s --node-ip` (e.g., BIG-IP pool member target) |
| `k8s_node_iface` | `K8S_NODE_IFACE` | `ens6` | Remote Ubuntu data-plane NIC configured via netplan |
| `k8s_node_cidr` | `K8S_NODE_CIDR` | `10.1.10.100/24` | CIDR applied to `k8s_node_iface` via `/etc/netplan/60-k8s-dataplane.yaml` |
| *(env only)* | `K8S_SSH_KEY` | `""` | Optional SSH private key path instead of password auth |
| `ngf_namespace` | `NGF_NAMESPACE` | `nginx-gateway` | NGINX Gateway Fabric namespace |
| `rag_namespace` | `RAG_NAMESPACE` | `rag-app` | Primary RAG & GAIE workloads namespace |
| `rag_host` | `RAG_HOST` | `rag.appworld.example` | External application hostname |
| `cis_namespace` | `CIS_NAMESPACE` | `cis-system` | F5 BIG-IP CIS namespace |
| `cis_version` | `CIS_VERSION` | `v2.20.0` | CIS CRD & container release |
| `cis_pool_member_type` | `CIS_POOL_MEMBER_TYPE` | `nodeport` | CIS pool member mode (`nodeport` or `cluster`) |
| `nic_namespace` | `NIC_NAMESPACE` | `nginx-ingress` | Legacy NGINX Ingress Controller namespace |
| `nic_ingress_class` | `NIC_INGRESS_CLASS` | `nginx-legacy` | Legacy NIC `IngressClass` name |
| `nginx_plus` | `NGINX_PLUS` | `true` | Deploy NGINX Plus (`true`) or Open Source NGINX (`false`) for NIC & NGF |
| `nginx_secrets_dir` | `NGINX_SECRETS_DIR` | `""` | Path containing `nginx-repo.crt`, `nginx-repo.key`, `nginx-repo.jwt` (auto-detects `nginx/secrets` or `~/nginx/secrets`) |
| `ngf_initial_version` | `NGF_INITIAL_VERSION` | `v2.8.0` | Initial unpatched NGF version for Ticket 06 |
| `ngf_patched_version` | `NGF_PATCHED_VERSION` | `v2.9.1` | Patched NGF chart pre-cached for Ticket 06 |
| `gaie_version` | `GAIE_VERSION` | `v1.5.0` | GAIE CRDs & `inferencepool` Helm chart version |
| `legacy_namespace` | `LEGACY_NAMESPACE` | `legacy-web` | Conflicting Ingress namespace (Ticket 01) |
| `untrusted_namespace` | `UNTRUSTED_NAMESPACE` | `untrusted-dev` | Unapproved route rejection namespace (Ticket 02) |
| `staging_namespace` | `STAGING_NAMESPACE` | `staging-rag` | GitOps PR #418 namespace (Ticket 08) |
| `shared_namespace` | `SHARED_NAMESPACE` | `rag-shared` | Cross-namespace `vector-svc` target (Ticket 08) |
| `lab_port` | `LAB_PORT` | `3000` | Port used by `labctl serve --no-docker` |
| *(env only)* | `VERIFIER_PORT` | `9090` | Port used by [`lab05-verifier.py`](lab05-verifier.py) for live `:::validation` **Verify** checks |

## Useful Flags

- `--nginx-secrets-dir <dir>`: Path to the directory containing `nginx-repo.crt`, `nginx-repo.key`, and `nginx-repo.jwt` (used to provision `nginx-plus-registry-secret`, `nplus-license`/`license-token`, and `nginx-repo-tls`).
- `--oss-nginx`: Override `nginx_plus: true` and deploy open-source NGINX instead of NGINX Plus.
- `--skip-bigip`: Skip BIG-IP iControl REST setup (partition, iRules, TLS profile check, config save).
- `--skip-k8s-install`: Skip remote `k3s` installation on `App-Backend` and use existing `~/.kube/config`.
- `--skip-prereqs`: Skip `apt`, `kubectl`, `helm`, `node`, and `/etc/hosts` setup.
- `--as3-rpm <path|url>`: Upload and install the AS3 RPM onto BIG-IP if AS3 is not already present.
- `--with-portal`: Run `labctl validate`, start [`lab05-verifier.py`](lab05-verifier.py) on `VERIFIER_PORT` (`9090`), and start `labctl serve --no-docker` in the background.

## Reset / Cleanup (`cleanup-lab05.sh`)

Use [`cleanup-lab05.sh`](cleanup-lab05.sh) to reset Kubernetes on the Ubuntu host cleanly between test runs:

```bash
chmod +x cleanup-lab05.sh

# Preview planned cleanup
./cleanup-lab05.sh --dry-run

# Fast reset: remove Lab 5 Helm releases, namespaces, CRDs, and Jump-Host staging files (keeps k3s running)
./cleanup-lab05.sh -y

# Full k3s uninstall on App-Backend (keeps jumphost repo/tools)
./cleanup-lab05.sh --full-k3s-reset -y

# Reset only the lab guide UI/score database (stops portal on port 3000, deletes data/lab.db, restarts portal)
./cleanup-lab05.sh --reset-lab-guide -y

# Complete wipe: stops portal on port 3000, uninstalls k3s on App-Backend,
# and removes all k3s/kubectl/helm items, staging dirs, ~/nginx, and /etc/hosts entry (keeps ~/f5-aw-lab-framework)
./cleanup-lab05.sh --purge-all -y
```

Additional cleanup flags:
- `--reset-lab-guide`: Stop the portal on `LAB_PORT` (`3000`), remove `../data/lab.db`, and restart the portal on `LAB_PORT` (`3000`).
- `--stop-portal`: Stop any running lab portal on `LAB_PORT` (default `3000`).
- `--purge-gateway-crds`: Also delete `*.gateway.networking.k8s.io` CRDs during fast reset.
- `--keep-assets`: Keep `~/.lab05-deploy`, `~/ticket06-cve-upgrade`, and `~/gitops-gateway-guardrails`.
- `--reset-network`: With `--full-k3s-reset`, also delete `/etc/netplan/60-k8s-dataplane.yaml` (`ens6`).
- `--clean-bigip`: Also remove the `k8s` partition and Lab 5 iRules on BIG-IP.
