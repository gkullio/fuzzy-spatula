# AppWorld FY27 — Lab 5 Authoring Workspace

Authoring, review, and presentation workspace for **F5 AppWorld FY27 Lab 5**:  
**Beyond Ingress: Kubernetes Traffic with Gateway API, BIG-IP CIS, and NGINX Gateway Fabric** (`beyond-ingress-gateway-api`).

---

## Repository Structure

```text
.
├── .github/
│   └── ISSUE_TEMPLATE/
│       └── ticket-change.md                   # GitHub Issue template for adding or modifying tickets
├── README.md                                  # Repository overview, setup, and expectations
├── llms.txt                                   # Authoring & contribution guide for contributors and LLMs
├── infrastructure-test.md                     # Three-plane lab infrastructure blueprint & deployment guide
├── docs/
│   ├── lab-05/                                # Current Lab 5 syllabus & master content (mk2)
│   │   ├── beyond_ingress_lab_content_mk2.md
│   │   ├── beyond_ingress_syllabus_and_toc_mk2.md
│   │   └── archive/                           # Superseded v1 drafts (read-only reference)
│   └── reference/                             # AppWorld FY27 governance & onboarding docs (read-only)
│       ├── AppWorldLabs2027 - Approved.xlsx
│       ├── Lab Development Framework Requirements FY27.docx
│       └── lab_framework_onboard.md
├── lab-05-beyond-ingress-gateway-api-draft/   # Active Lab 5 staging directory (10 tickets + manifest)
│   ├── README.md                              # Staging overview & promotion instructions
│   ├── lab.yaml                               # Lab manifest, components, scoring, and UDF telemetry
│   ├── dev-context.yaml                       # Non-secret local template variable overrides
│   ├── assets/                                # Lab diagrams and static media
│   ├── tickets/                               # Active 10-ticket baseline (validated directly by labctl)
│   │   ├── wording.yaml                       # UI branding, sidebar labels, /summary, and /info tables
│   │   ├── ANSWER_KEY.md                      # Complete instructor answer key & hints guide
│   │   └── 01-cis-ingress-sprawl/ ... 10-ai-inference-hardening/
│   ├── supplemental-tickets/                  # Optional F5 WAF for NGINX ticket variants (6a, 7a, 8a, 10a)
│   └── working-tickets/                       # Sandbox / ideation area for new ticket ideas & WIP scenarios
├── presentations/                             # Output directory for generated Lab 5 PowerPoint decks
│   └── Lab05-Beyond-Ingress-Briefing-Draft.pptx
└── templates/
    └── powerpoint/                            # Approved F5 corporate templates (read-only)
        └── AppWorld-2027-Template-with-Supplemental.potx
```

> **Ignored local directories:** Per `.gitignore`, the upstream framework repository (`f5-aw-lab-framework/`) and local editor/tooling files are intentionally excluded from this repository so upstream framework code is never pushed here.

---

## Using `llms.txt` (Contributors & AI Assistants)

If you are creating new tickets, designing scenarios for existing or new personas, or using an AI coding assistant to contribute to this repository, start by reading **[`llms.txt`](llms.txt)**.

`llms.txt` serves as the precision authoring reference for this repository and includes:
- Copy-paste schemas for `module.yaml` and `<NN>-<scenario>.md` ticket files
- Persona definitions and the checklist for introducing new personas
- Supported `:::` component tiers, `:::test` types, progressive hint penalties, and optional scored `:::validation` rules
- Required synchronization steps (`tickets/ANSWER_KEY.md`, `tickets/wording.yaml`, `dev-context.yaml`, `lab.yaml`) and secrets/telemetry guardrails
- Local `labctl` validation, testing, preview, reset, and promotion steps

---

## Submitting Ticket Changes (Issue Template & Workflow)

To propose a new ticket, update an existing scenario, or report a ticket fix, use the GitHub Issue template at **[`.github/ISSUE_TEMPLATE/ticket-change.md`](.github/ISSUE_TEMPLATE/ticket-change.md)**:

1. **Open an issue:** On GitHub, go to **Issues → New issue** and select **Ticket Add / Modify** (loaded from the default branch `main`).
2. **Specify the target & spec:** Provide the target folder/slug under `lab-05-beyond-ingress-gateway-api-draft/tickets/` (e.g., `04-gateway-api-canary` or a new `11-new-scenario`), persona, estimated minutes, narrative framing, 3 outcome-based Mission Goals, and the 3 scored `:::test` checks + `:::validation` criteria.
3. **Implement in draft:** Make edits under `lab-05-beyond-ingress-gateway-api-draft/` (updating `module.yaml`, `<NN>-<slug>.md`, and—when applicable—`tickets/wording.yaml`, `tickets/ANSWER_KEY.md`, `lab.yaml`, and `dev-context.yaml`).
4. **Validate before review:** Run `labctl validate` and `labctl test` locally against `lab-05-beyond-ingress-gateway-api-draft/` and verify every item in the template's **Authoring Checklist**.

> **Note for automated / cloud coding agents:** Because `f5-aw-lab-framework/` and `AGENTS.md` are excluded via `.gitignore`, cloud-hosted agents operating only on this remote repository do not have access to `labctl` unless provided separately—always run `labctl validate` locally before promoting changes.

---

## What Is Expected

### 1. Lab 5 Content & Authoring Standards
- **Draft-first workflow:** All ticket authoring, manifest updates, and reviews happen in `lab-05-beyond-ingress-gateway-api-draft/` first. Promote into `f5-aw-lab-framework/labs/lab-05-beyond-ingress-gateway-api/` only after `labctl validate` passes and changes are approved.
- **Outcome-based ticket format:**
  - 10 tickets (`01`–`10`) spanning 5 engineering personas (**Network Engineer**, **DevOps Engineer**, **SecOps Engineer**, **DevSecOps Engineer**, and **AI Engineer**).
  - Each ticket has `module.yaml` + `<NN-slug>.md` with **3 verifiable Mission Goals**—written as outcome-based engineering scenarios rather than click-by-click walkthroughs.
- **Scoring & hints contract:**
  - **30 points per ticket** (3 × 10-point `:::test` checks) × 10 tickets = **300 points** + **10-point completion bonus** (`scoring.completion_bonus: 10`) = **310 max points**.
  - Every `:::test` block includes two progressive hints: Hint 1 (`penalty: 2` → 8 pts) as a light conceptual nudge, and Hint 2 (`penalty: 3` → 5 pts) with targeted direction.
  - **No UI screenshots in hints.**
  - Keep `tickets/ANSWER_KEY.md` synchronized whenever ticket questions, answers, or hints change (and `supplemental-tickets/ANSWER_KEY.md` for supplemental WAF variants).
- **Supplemental & working ticket folders:**
  - `lab-05-beyond-ingress-gateway-api-draft/supplemental-tickets/` contains optional **F5 WAF for NGINX** ticket variants (`6a`, `7a`, `8a`, `10a`) that extend/replace Scenarios `06`, `07`, `08`, and `10` when NGINX Plus + App Protect WAF sidecars are deployed.
  - `lab-05-beyond-ingress-gateway-api-draft/working-tickets/` is a staging sandbox for new ticket ideas or experimental scenarios before they are finalized.
  - Both folders sit directly under `lab-05-beyond-ingress-gateway-api-draft/` (outside `tickets/`), so `labctl validate` runs cleanly against the draft without extra exclusions. Do not copy `supplemental-tickets/` or `working-tickets/` into `f5-aw-lab-framework/labs/lab-05-beyond-ingress-gateway-api/` when promoting the production ticket set.
- **Secrets & telemetry safety:**
  - Never commit passwords, API tokens, private keys, or cloud credentials into YAML or Markdown.
  - Preserve the `telemetry` keys (`enabled`, `bucket`, `lab_name: aw27lab05gatewayapi`, `user_prefix: ANVIL`, `progress_metric`, `heartbeat_interval_sec`) in `lab.yaml`.

### 2. Presentations & Reference Materials
- **Corporate templates (`templates/powerpoint/`):** Treat as **read-only** base templates (e.g., `AppWorld-2027-Template-with-Supplemental.potx`). Never overwrite or delete them.
- **Generated decks (`presentations/`):** Save all generated or edited Lab 5 PowerPoint decks here.
- **Reference & archive docs (`docs/reference/`, `docs/lab-05/archive/`):** Keep intact as read-only governance and historical records.

---

## Local Validation & Preview Setup

Because `f5-aw-lab-framework/` is excluded by `.gitignore`, clone it locally at the repository root to validate, test, and preview the Lab 5 draft:

```bash
# 1. Clone the upstream framework alongside this repository (ignored by git)
git clone https://github.com/f5devcentral/f5-aw-lab-framework.git

# 2. Install framework dependencies (Node.js >= 20; use CLI-only install if only validating)
cd f5-aw-lab-framework
npm run install:all
# Or for validation only:
# npm install --prefix cli

# 3. Validate the Lab 5 draft manifest, tickets, wording, and component schemas
node cli/bin/labctl.js validate --dir ../lab-05-beyond-ingress-gateway-api-draft

# 4. Run automated scoring tests
node cli/bin/labctl.js test --dir ../lab-05-beyond-ingress-gateway-api-draft

# 5. Preview locally in a browser
node cli/bin/labctl.js serve --no-docker --dir ../lab-05-beyond-ingress-gateway-api-draft --port 3000
```

### Full Lab Infrastructure Deployment

For standing up the complete three-plane environment (BIG-IP VE + Kubernetes cluster with legacy NGINX Ingress Controller and NGINX Gateway Fabric + Jump Host/Lab Runner) used across Tickets `01`–`10`, follow **[`infrastructure-test.md`](infrastructure-test.md)**. It documents VM sizing, required product versions, iRules, Helm installs, workload manifests, and gotchas.

### Promoting Approved Changes
1. Copy `lab.yaml`, `dev-context.yaml`, `assets/`, and `tickets/` from `lab-05-beyond-ingress-gateway-api-draft/` into `f5-aw-lab-framework/labs/lab-05-beyond-ingress-gateway-api/` (leaving draft-only `README.md`, `supplemental-tickets/`, and `working-tickets/` in the staging directory).
2. Re-run `labctl validate` and `labctl test` against `labs/lab-05-beyond-ingress-gateway-api`.
3. Confirm `git status` inside `f5-aw-lab-framework/` shows modifications **only** under `labs/lab-05-beyond-ingress-gateway-api/` before committing or opening a PR upstream.
