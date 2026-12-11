# Lab Title: <Lab Name>

**Lab Owner:** <Name>
**Topic:** <Product / Technology>
**Duration:** Pre-Lab 30 min · Execution 90 min
**Total Scenarios:** <#>

<!-- Hints must not include screenshots of product or platform interfaces. -->

---

## Scenario <#>: <Scenario Title>

### Scenario
<!-- Persona: The role the participant assumes (if applicable). -->
- **Persona:** <Enter persona>

<!-- Situation: The problem the participant encounters. -->
- **Situation:** <Enter situation>

<!-- Goal: The outcome the participant must achieve. -->
- **Goal:** <Enter goal>

<!-- Action: The work the participant performs in the lab environment. -->
- **Action:** <Enter action>

<!-- Result: What success or failure looks like once the objective is validated. -->
- **Result:** <Enter result>

### Hints
<!-- Hint 1: A light nudge toward the right approach. Do not reveal the solution. -->
- **Hint 1:** <Enter Hint 1 text shown to the participant>

<!-- Hint 2: More specific, targeted direction. May include exact settings or commands. -->
- **Hint 2:** <Enter Hint 2 text shown to the participant>

### Verification
<!-- Method: Script, curl, input field, status indicator, or other. -->
- **Method:** <Enter method>

<!-- Steps: The checks the lab environment runs to confirm success. -->
- **Steps:**
  1. <Enter verification step>
  2. <Enter verification step>

<!-- Expected Outcome: What the check must return to confirm success. -->
- **Expected Outcome:** <Enter expected outcome>

<!-- Required Integrations: Systems, APIs, or tools needed to run the check, or "None". -->
- **Required Integrations:** <Enter required integrations>

### Scoring
| Hints Used | Points |
|---|---|
| None | 10 |
| Hint 1 | 8 |
| Hint 2 | 5 |

---

## Scenario 1: Block a Known Bad User-Agent (Example)

### Scenario
- **Persona:** You are a security analyst who has identified a recurring automated threat targeting the application.
- **Situation:** Requests using the user-agent string `badactor` are being sent repeatedly to scrape application data and probe endpoints. The traffic pattern is consistent, and the client signature is known.
- **Goal:** Block all traffic that identifies itself with the `badactor` user-agent at the proxy layer before it reaches the application.
- **Action:** Create a rule or policy on the proxy to reject any request where the `User-Agent` header equals `badactor`.
- **Result:** User-agent `badactor` was blocked.

### Hints
<!-- Hint 1: A light nudge toward the right approach. Do not reveal the solution. -->
- **Hint 1:** Think about which part of an HTTP request identifies the client, and where the proxy can inspect it before forwarding traffic.

<!-- Hint 2: More specific, targeted direction. May include exact settings or commands. -->
- **Hint 2:** Create a rule that matches the `User-Agent` request header against the exact value `badactor`, and set the rule's action to reject the request (e.g., return HTTP 403).

### Verification
- **Method:** curl
- **Steps:**
  1. `curl -s -o /dev/null -w "%{http_code}" -A "badactor" http://<app-url>/`
  2. `curl -s -o /dev/null -w "%{http_code}" -A "Mozilla/5.0" http://<app-url>/`
- **Expected Outcome:** Step 1 returns a blocked response (e.g., `403`); Step 2 returns `200`, so legitimate traffic is unaffected.
- **Required Integrations:** Lab validation runner with network access to the proxy endpoint.

### Scoring
| Hints Used | Points |
|---|---|
| None | 10 |
| Hint 1 | 8 |
| Hint 2 | 5 |