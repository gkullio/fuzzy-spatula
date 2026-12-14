---
name: Ticket Add / Modify
about: Request a new ticket or propose changes to an existing ticket
title: "[Ticket]: "
labels: ticket
assignees: ''
---

## Change Type
- [ ] Add new ticket
- [ ] Modify existing ticket
- [ ] Fix bug / typo in existing ticket

## Ticket Details
- **Ticket Folder / Slug:** `NN-ticket-slug` (under `tickets/`)
- **Persona:** <!-- Network Engineer | DevOps Engineer | SecOps Engineer | DevSecOps Engineer | AI Engineer -->
- **Estimated Minutes:** <!-- e.g., 10 -->

## Summary of Change
<!-- Describe what is being added or changed, and why. If modifying an existing ticket, note what should stay unchanged. -->


## Situation & Narrative Framing
<!-- Operational context, framing component (e.g., :::email, :::alert, :::chat), and any dev-context.yaml variables to use. -->


## Mission Goals (3 Verifiable Outcomes)
<!-- Outcome-based goals matching key_learnings in module.yaml (avoid click-by-click instructions). -->
1. 
2. 
3. 

## Scored Checks (`:::test`) & Validation (`:::validation`)
<!-- 3 :::test blocks (10 pts each): Hint 1 (penalty: 2, light nudge), Hint 2 (penalty: 3, targeted direction), explanation. -->

**Check 1** (`multiple-choice` / `checklist` / `free-response` / `ordering` / `matching`):
- Question / expected answer:
- Hint 1 (penalty 2):
- Hint 2 (penalty 3):

**Check 2**:
- Question / expected answer:
- Hint 1 (penalty 2):
- Hint 2 (penalty 3):

**Check 3**:
- Question / expected answer:
- Hint 1 (penalty 2):
- Hint 2 (penalty 3):

**Validation block (`:::validation`):**
- Check 1:
- Check 2:
- Check 3:

## Expected Files to Update
- [ ] `tickets/<NN-slug>/module.yaml`
- [ ] `tickets/<NN-slug>/<NN>-<slug>.md`
- [ ] `tickets/wording.yaml`
- [ ] `tickets/ANSWER_KEY.md`
- [ ] `lab.yaml` / `dev-context.yaml` (if adding new components or template variables)

## Authoring Checklist
- [ ] Scenario is outcome-based with 3 verifiable goals (not a click-by-click walkthrough)
- [ ] 3 `:::test` blocks totaling 30 points (10 pts each; Hint 1 penalty 2, Hint 2 penalty 3; no UI screenshots in hints)
- [ ] No hardcoded passwords, tokens, or secrets in YAML or Markdown
- [ ] Passes `labctl validate` (and `labctl test` when applicable)
