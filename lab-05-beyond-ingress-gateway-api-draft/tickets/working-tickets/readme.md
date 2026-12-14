# Working Tickets — New Ideas & In-Progress Scenarios

This directory (`lab-05-beyond-ingress-gateway-api-draft/tickets/working-tickets/`) is a **sandbox and ideation staging area** for drafting new Lab 5 ticket ideas, experimental scenarios, or alternative tracks before they are finalized and promoted into the active 10-ticket set (`01`–`10`) or [`../supplemental-tickets/`](../supplemental-tickets/).

---

## Purpose & When to Use This Directory

Use `working-tickets/` when you want to:
- Sketch out **new scenario concepts** (e.g., new personas, emerging CVE responses, observability/OpenTelemetry, advanced Gateway API or BIG-IP CIS patterns).
- Prototype **alternate ticket drafts** or major rewrites without disturbing the validated baseline tickets (`01-cis-ingress-sprawl/` through `10-ai-inference-hardening/`).
- Store **notes, prompt ideas, or partial `module.yaml` / `.md` drafts** before running full schema validation.

---

## Authoring Workflow (Ideas → Validated Tickets)

1. **Draft Here First:** Create a subfolder (`<idea-slug>/`) or Markdown notes inside `working-tickets/`. Aim for Lab 5's outcome-based format when ready to formalize:
   - `module.yaml` (`title`, `estimated_minutes`, `business_context`, `key_learnings`)
   - `<NN>-<slug>.md` (3 verifiable **Mission Goals**, outcome-based **Action**, 3 × 10-pt `:::test` checks with 2 progressive hints, and `:::validation` checks)
2. **Graduate to Active or Supplemental Tickets:**
   - Move finalized core scenarios into `tickets/<NN-slug>/` and update `tickets/ANSWER_KEY.md`, `tickets/wording.yaml`, and `dev-context.yaml`.
   - Move finalized optional/alternate scenarios (such as WAF variants) into `tickets/supplemental-tickets/` and update `tickets/supplemental-tickets/ANSWER_KEY.md`.
3. **Exclude During Promotion / `labctl validate`:** Because `f5-aw-lab-framework` treats every immediate subdirectory under `tickets/` as an active exercise module, `working-tickets/` (and `supplemental-tickets/`) must **not** be copied into `f5-aw-lab-framework/labs/lab-05-beyond-ingress-gateway-api/tickets/` when validating or promoting the live lab.
