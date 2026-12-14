# Lab 5 Draft Staging Directory (`lab-05-beyond-ingress-gateway-api-draft`)

This directory is a **standalone, review-ready scaffold** of all 10 tickets (30 goals total) for **AppWorld 2027 — Lab 5: Beyond Ingress: Kubernetes Traffic with Gateway API, BIG-IP CIS, and NGINX Gateway Fabric**.

It lives outside `f5-aw-lab-framework/` so you can review, edit, and refine every ticket before copying it into `f5-aw-lab-framework/labs/lab-05-beyond-ingress-gateway-api/`.

## Contents

- `lab.yaml` — Lab manifest, enabled components (`email`, `terminal`, `alert`, `chat`, `diagram`, `validation`), scoring (`+10` completion bonus), and telemetry (`aw27lab05gatewayapi`).
- `dev-context.yaml` — Local template variable overrides (`bigip_vip`, `rag_host`, `ngf_namespace`, `rag_namespace`, etc.).
- `tickets/wording.yaml` — Lab UI wording, navigation labels (`Ticket` / `Tickets`), and `/info` component reference table.
- `tickets/01-cis-ingress-sprawl/` through `tickets/10-ai-inference-hardening/` — All 10 multi-goal scenarios (`module.yaml` + `01-scenario.md`, 3 scored `:::test` checks + `:::validation` per ticket = 300 exercise pts + 10 completion bonus = 310 max pts).
- `tickets/supplemental-tickets/` — Optional **F5 WAF for NGINX** variants (`6a`, `7a`, `8a`, `10a`) plus [`tickets/supplemental-tickets/ANSWER_KEY.md`](tickets/supplemental-tickets/ANSWER_KEY.md) and [`tickets/supplemental-tickets/README.md`](tickets/supplemental-tickets/README.md) for WAF-enabled builds.
- `tickets/working-tickets/` — Sandbox directory ([`tickets/working-tickets/readme.md`](tickets/working-tickets/readme.md)) for drafting new ticket ideas or experimental scenarios before graduating them to active or supplemental tickets.

## Promoting to `f5-aw-lab-framework` When Ready

1. Copy the contents of this directory (excluding this `README.md`, `tickets/supplemental-tickets/`, and `tickets/working-tickets/`—since `labctl validate` expects every immediate folder under `tickets/` to contain a `module.yaml`) into `f5-aw-lab-framework/labs/lab-05-beyond-ingress-gateway-api/` (replacing the starter `tickets/01-getting-started/` folder).
2. From `f5-aw-lab-framework/`:
   ```bash
   npm run install:all
   node cli/bin/labctl.js validate --dir labs/lab-05-beyond-ingress-gateway-api
   node cli/bin/labctl.js test --dir labs/lab-05-beyond-ingress-gateway-api
   node cli/bin/labctl.js serve --no-docker --dir labs/lab-05-beyond-ingress-gateway-api --port 3000
   ```
