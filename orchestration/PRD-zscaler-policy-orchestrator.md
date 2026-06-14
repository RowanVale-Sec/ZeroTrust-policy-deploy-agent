# PRD — Zscaler Policy-as-Code Orchestrator (MVP)

> **Status:** Ready for agent
> **Triage label:** `ready-for-agent`
> **Scope:** MVP vertical slice — one policy type (ZIA URL Filter), end-to-end against the lab Zscaler tenant.

---

## Problem Statement

Today, every Zscaler ZIA/ZPA policy change in the lab tenant goes through one of two unsatisfactory paths:

- **Console clicks.** Operators log into the Zscaler admin console and create rules by hand. No version history, no peer review, no rollback, and every operator has to know the UI by heart. This is what the existing repo's policy-as-code work is replacing for *manually-authored* changes (see `Terraform Scripts/Zscaler/README.md`).

- **ServiceNow tickets that don't connect to anything.** Multiple IT teams submit ServiceNow requests to create or update ZPA/ZIA policies. A CAB process approves them. Today, fulfilling an approved ticket is a manual hand-off: a fulfiller reads the ticket, logs into Zscaler (or writes a PR by hand in this repo), makes the change, then closes the ticket. The hand-off is slow, error-prone, and the link between "what CAB approved" and "what was deployed" exists only in the fulfiller's head.

From the requester's perspective: *"I filed a CAB-approved ticket days ago and I still don't know if my policy is live."* From the security/audit perspective: *"We have no machine-verifiable evidence that what CAB approved is what's actually running in Zscaler."* From the fulfiller's perspective: *"Every ticket is a fresh manual translation from English to Zscaler config, and I am the bottleneck."*

## Solution

An **orchestrator** that sits between ServiceNow and the existing Zscaler policy-as-code Terraform pipeline. When a CAB-approved policy-change ticket appears in ServiceNow, the orchestrator:

1. Atomically claims the ticket (idempotency lock).
2. Re-verifies approval is still in force.
3. Validates that the requester provided all security-material fields; halts and asks for more info if not.
4. Extracts a structured `PolicyChangeRequest` spec from the ticket.
5. Validates security-material enums (e.g., URL categories) against the live Zscaler tenant catalogue.
6. Creates a GitHub Issue containing the **authoritative spec** and instructions for GitHub Copilot Agent.
7. GitHub Copilot Agent generates a PR that translates the spec into a YAML policy file in this repo, runs local validation, and opens the PR.
8. Existing CI runs `terraform plan` against HCP Terraform Cloud and posts results.
9. Human peer review on the PR; on merge, existing CI runs `terraform apply`.
10. Orchestrator verifies the deployed Zscaler policy matches the approved spec field-by-field via Zscaler API.
11. On success: closes the SNOW ticket with full audit trail. On failure: halts, notifies, leaves a human to decide next steps.

The pipeline is **deterministic where it matters** (state transitions, approval re-verification, field comparison) and uses **bounded LLM calls** (Foundry agents with strict JSON-schema output) only for narrow tasks (free-text → structured extraction, drafting an Issue body). Copilot Agent does the file-writing and local validation because it has the working tree and can run `terraform validate`. The repo is the source of truth; the live Zscaler tenant is read-only for the orchestrator (no drift reconciliation).

MVP scope is one policy type — **ZIA URL Filtering, Create + Update** — end-to-end against the lab tenant. All other policy types and Delete operations are explicit non-goals for MVP.

## User Stories

**Requester (someone filing a policy change in ServiceNow)**

1. As a requester, I want a dedicated ServiceNow catalog item for "ZIA URL Filter Policy Request", so that I'm not shoehorning a policy change into a generic support ticket.
2. As a requester, I want to choose between "Create new" and "Update existing" on the same form, so that I don't have to learn two different catalog items.
3. As a requester filing an Update, I want to describe my desired change in business terms ("add these URL categories to whatever rule blocks social media for Mumbai") without having to know the underlying rule name, so that I don't have to be a Zscaler administrator to file a ticket. The orchestrator identifies the target rule from intent + scope, grounded on SNOW history and the repo.
4. As a requester filing an Update who *does* know the exact rule, I want an optional advanced field where I can specify it directly, so that I can short-circuit ambiguity when I have the technical context.
5. As a requester, I want the form to expose security-material fields (action, url_categories, scope) as typed inputs with dropdowns sourced from the live Zscaler tenant catalogue and our repo, so that I cannot submit invalid enum values.
6. As a requester, I want to provide a free-text business justification, so that CAB has context for their decision.
7. As a requester, I want the form to be the same minimum fields as the equivalent ZIA URL filter YAML schema, so that what I submit is exactly what gets deployed (no engineer-side translation losing fidelity).
8. As a requester, when I omit a required field, I want the form to reject the submission with a clear "missing field X" message, so that I don't waste CAB time.
9. As a requester, when the orchestrator later finds my ticket is missing optional clarifying info, I want a SNOW worknote describing exactly what's missing, so that I know how to update the ticket.
10. As a requester, I want progress updates posted as SNOW worknotes on my ticket (orchestrator picked it up, change deployed, verification passed), so that I can track status entirely in SNOW without needing access to GitHub, Foundry, or HCP Terraform.

**CAB approver**

12. As a CAB approver, I want to see the requester-provided fields exactly as the requester submitted them, with no agent-inferred values mixed in, so that I'm approving what the human asked for.
13. As a CAB approver reviewing an Update ticket, I want a structured summary of what fields are being changed (current value → proposed value) auto-rendered on the SNOW ticket — generated deterministically from the requester's input and the current rule state, not by an LLM — so that I can assess the security impact at a glance without leaving SNOW.
14. As a CAB approver, I want my approval timestamp to be the gating signal — nothing in the deployment pipeline runs before that timestamp exists, so that "approval-before-action" is enforceable.
15. As a CAB approver, I want re-verification at execution time — if approval is revoked between CAB and pickup, the orchestrator must halt — so that revocations are honored.

**Orchestrator operator (on-call engineer investigating stuck or failed tickets)**

16. As an operator, I want every ticket to have a single `u_orchestrator_status` field showing its current state, so that I can see at a glance where it is.
17. As an operator, I want every state transition to write a grep-able worknote with prefix `[ORCH:<state>]`, so that I can reconstruct a ticket's history quickly.
18. As an operator, I want each worknote to include links to the relevant GitHub Issue, PR, HCP run, and Foundry workflow trace, so that I can drill into any system in one click.
19. As an operator, I want a structured `u_orchestrator_last_error` field with `{code, message, system, retryable, timestamp}`, so that I don't have to parse free-text errors.
20. As an operator, I want a `Retry` action on a failed ticket that re-runs from the last attempted state, so that transient failures don't require engineering involvement.
21. As an operator, I want a `Force-fail` action that marks the ticket as cancelled with an audit worknote, so that I can abort unrecoverable tickets cleanly.
22. As an operator, I want a `Skip verification` action (high-trust, audit-logged separately) for the case where verification has a known false-positive and the live policy is correct, so that I can unblock without engineering.
23. As an operator, I want a `Force-release-lock` action that releases a stuck per-rule lock, so that a crashed prior run doesn't block other tickets indefinitely.
24. As an operator investigating a verification failure, I want the field-level diff (expected vs live) in the SNOW worknote, so that I know whether to revert, accept, or fix-forward without opening Zscaler.
25. As an operator, I want to receive a Teams notification within minutes when a ticket hits `verification_failed`, so that I don't have to watch a queue.
26. As an operator, I do NOT want the orchestrator to auto-rollback on verification failure, so that the system never reverts a state nobody asked it to revert.

**Engineering peer reviewer (reviewing the Copilot-generated PR)**

27. As a PR reviewer, I want the PR description to link back to the SNOW ticket and the GitHub Issue, so that I have full context.
28. As a PR reviewer reviewing an Update PR, I want a clear before/after diff of the changed YAML in the PR itself (which GitHub renders natively), so that I can validate the change matches the approved spec.
29. As a PR reviewer, I want a CI check that fails if the PR modifies any file outside the policy folder for its declared policy type, so that I don't have to manually audit scope.
30. As a PR reviewer, I want `CODEOWNERS` to require my review for any file outside the policy folder, even on Copilot-authored PRs, so that scope violations cannot merge without explicit human override.
31. As a PR reviewer, I want the PR's YAML to be a clean translation of the spec in the Issue — no creative additions, no field reordering — so that my review is a fast correctness check, not a content review.
32. As a PR reviewer, when the YAML's security-material values don't match the spec, I want to bounce the PR back rather than fix it inline, so that the SNOW audit trail stays the system of record.

**Security / compliance auditor (post-hoc)**

33. As an auditor, I want every deployed Zscaler change to trace back to a SNOW ticket via a stable `u_orchestrator_run_id`, so that "what is this policy and why is it there?" is answerable from any starting point.
34. As an auditor, I want the `PolicyChangeRequest` spec (the immutable contract) stored on the SNOW ticket, so that I can compare what was approved to what was deployed.
35. As an auditor, I want the field-by-field verification result stored on the ticket, so that I have machine-verifiable evidence that the deployed state matches the approved state.
36. As an auditor, I want no orchestrator agent to be able to bypass approval verification, so that a buggy or compromised LLM prompt cannot deploy unapproved changes.
37. As an auditor, I want secrets centralized in Azure Key Vault with per-identity scoped read access and Entra audit logs, so that "who could read what credential when" is answerable.
38. As an auditor, I want the fulfilling team (the orchestrator, in our case) to close the ticket on successful verification — not the requester — so that the close action represents "work done and verified," matching standard ITIL fulfillment semantics. Requesters can reopen the ticket if the change does not work as expected from their perspective.

**Platform engineer (maintaining the orchestrator)**

39. As a platform engineer, I want the Foundry workflow YAML in this repo, so that workflow changes go through PR review like the policy YAML does.
40. As a platform engineer, I want SDK-authored Foundry agents with version-suffixed names (`extract_policy_change_request_v1`, `v2`, …) referenced by ID from the workflow YAML, so that prompt changes are atomic and reviewable.
41. As a platform engineer, I want unit tests for each agent (fixture input → assert JSON output) runnable in CI, so that prompt regressions are caught before merge.
42. As a platform engineer, I want unit tests for the Function's state machine (with fake SNOW/Foundry/GitHub clients), so that I can refactor without breaking idempotency or concurrency.
43. As a platform engineer, I want contract tests for the Foundry workflow with mocked MCP tools, so that workflow logic is exercised end-to-end without hitting live SNOW or Zscaler.
44. As a platform engineer, I want all test-generated Zscaler policies to use prefix `CI-TEST-<run_id>-` and a nightly teardown job to remove them, so that the lab tenant doesn't accumulate test pollution.
45. As a platform engineer, I want the orchestration code in its own `orchestration/` folder with its own `orchestration-ci.yml`, so that orchestration changes don't trigger the Terraform plan workflow and vice versa.
46. As a platform engineer, I want the SNOW catalog item, custom fields, client scripts, and reference table definitions exported as a ServiceNow Update Set (XML) committed to this repo under `orchestration/snow/update-sets/`, and deployed to SNOW instances via the SNOW CICD REST API on merge, so that SNOW configuration changes are PR-reviewed and version-controlled alongside the rest of the orchestrator.
47. As a platform engineer, I want a clear separation between SNOW design work (done in a dev SNOW instance via the SNOW UI) and SNOW deployment (automated from this repo), so that the SNOW developer experience matches SNOW's native authoring tools while still giving us code-review on configuration changes.

**Concurrency / safety**

48. As the system, I want at most one in-flight ticket per target rule at any time (per-rule lock), so that two simultaneous Updates cannot last-writer-win each other.
49. As the system, when a second ticket arrives for a locked rule, I want to park it in `awaiting_lock` state and retry on the next poll, so that the second ticket is preserved, not failed.
50. As the system, I want stale locks (older than 2 hours, holding ticket in terminal state) to be auto-released, so that crashes don't permanently block a rule.
51. As the system, I want a path-allowlist CI check on Copilot PRs as a backstop, so that even with the lock, a malformed PR cannot touch unrelated files.
52. As the system, I want approval re-verification immediately before creating the GitHub Issue, so that any revocation during the workflow run is honored.

## Implementation Decisions

### Architecture & flow

- **Architecture:** thin Azure Function (timer trigger, 60s) is the only long-running state machine; it polls SNOW and atomically claims approved tickets. Foundry Workflows (declarative YAML, version-controlled in this repo) is the per-ticket orchestrator. Foundry's role is bounded; the Function's role is durable.
- **Trigger:** polling, not webhooks. Latency irrelevant for a CAB-gated workflow; idempotency trivial via SNOW field as the lock; failure recovery is "next poll picks it up." Webhook path can be swapped in later by replacing the timer trigger with an HTTP trigger; workflow body unchanged.
- **Two Foundry workflows, not one:** `zia-url-filter-intake` (SNOW → GitHub Issue) and `zia-url-filter-verify` (post-deploy field comparison). The Function knits them together via SNOW state. Each workflow is small, separately versionable, separately testable. No long-running paused workflows.
- **SDK-authored Foundry agents, not portal-authored.** Prompt + JSON schema live in code, PR-reviewed, unit-testable. Each agent has a version-suffixed name; workflow YAML pins to a specific version. CI deploys the agent to Foundry on merge.

### Division of labor — Foundry vs. Copilot

- **Foundry workflow's job:** produce an authoritative, validated `PolicyChangeRequest` spec. Re-verify SNOW approval, validate required fields, extract structured spec from ticket (Agent #1), look up SNOW history + Zscaler MCP enum validation, draft Issue body (Agent #2 — body, **not** YAML), create GitHub Issue, update SNOW status.
- **Copilot Agent's job:** turn the spec into a passing PR. Read the Issue, explore the repo to learn naming/structural conventions, choose the filename, transcribe spec fields 1:1 to YAML, run local `yamllint` / `terraform fmt -check` / `terraform validate`, fix only formatting/lint issues, open the PR, comment back on the Issue. **Never edit values from the spec.** If the spec cannot be expressed in the YAML schema, comment on the Issue and stop.
- **The split exists because:** Foundry has SNOW history + Zscaler MCP access but no working tree; Copilot has the working tree, sibling files, and `terraform validate` but no SNOW context. Each does what only they can do.

### ServiceNow integration

- **New dedicated catalog item** `ZIA URL Filter Policy Request`, Create + Update modes on the same form (radio toggle). Separate from the existing generic Zscaler support catalog — different audience (change requesters, not helpdesk), different fulfiller queue, different CAB attachment.
- **Reference tables** synced nightly: URL categories (from Zscaler), existing rule names (from the repo's policy YAML filenames). Form dropdowns are sourced from these tables; no free-text enum entry.
- **Rule identification for Update tickets is intent-based, not selection-based by default.** Requester describes the change in business terms ("add SOCIAL_ADULT to the rule that blocks social media for Mumbai"); the Foundry intake workflow identifies the target rule from intent + scope, grounded on SNOW history and the repo's existing policy YAMLs. An optional advanced field lets power users specify the exact target rule name when they know it — short-circuits the workflow's identification step.
- **Pre-CAB structured diff for Update tickets** is generated by a **deterministic SNOW Client Script** (NOT an LLM, NOT the requester pasting YAML): once the workflow has identified the target rule and resolved the proposed values, it writes a structured "changes summary" worknote to the ticket *before CAB approval*, listing `field: current_value → proposed_value` for each changed field. CAB sees this on the ticket; the requester does not need to read or produce YAML. The diff generation is deterministic given the (current YAML, requester input) pair — same input always produces the same diff, no LLM judgment involved.
- **All fields editable** on Update (not field-scoped). CAB-visibility is preserved via the structured diff worknote.
- **Ticket close semantics:** the orchestrator (acting as the fulfilling team) closes the ticket on successful verification. Requester can reopen if the change does not work as expected, following standard ITIL conventions. Requesters do not close tickets themselves.

### SNOW custom fields

| Field | Purpose |
|---|---|
| `u_orchestrator_status` | one of: `null`, `processing`, `awaiting_info`, `awaiting_lock`, `awaiting_pr`, `awaiting_apply`, `awaiting_verification`, `verified`, `verification_failed`, `cancelled` |
| `u_orchestrator_run_id` | UUID issued at claim time; correlates across all systems |
| `u_orchestrator_last_error` | structured JSON: `{code, message, system, retryable, timestamp}` |
| `u_orchestrator_retry_count` | for the eventual-consistency retry on verification |
| `u_github_issue_url` | set by intake workflow |
| `u_github_pr_url` | set by Function on detection |
| `u_hcp_run_url` | set by Function on detection |
| `u_foundry_intake_run_url` | set by Function |
| `u_foundry_verify_run_url` | set by Function |
| `u_operator_action` | choice: `null`, `retry`, `force_fail`, `skip_verification`, `force_release_lock` — picked up on next poll, acted upon, then cleared |
| `u_resolved_policy_request` | the immutable `PolicyChangeRequest` JSON — the contract verification compares against |

### SNOW table `u_zscaler_policy_locks`

| Column | Purpose |
|---|---|
| `rule_id` (key) | composite `policy_type:filename`, e.g. `zia_url_filter:block-social-media` |
| `locked_by_run_id` | run UUID holding the lock |
| `locked_at` | timestamp; locks older than 2h auto-released if holding ticket is in a terminal state |
| `locked_ticket` | for traceability |

### State machine

```
null (new approved ticket)
  → processing (Function atomically claims; acquires per-rule lock)
      → awaiting_info (intake halted on missing required fields)
      → awaiting_pr (intake completed; GH Issue created)
          → awaiting_apply (Function detects PR merged)
              → awaiting_verification (Function detects HCP apply succeeded)
                  → verified (verify workflow passed → close SNOW)
                  → verification_failed (3 retries exhausted; halt + notify)
      → cancelled (operator force_fail, or approval revoked at re-verification)

awaiting_lock (rule held by another in-flight run) — retried on each poll until lock acquirable
```

### Verification semantics

- **Bar:** field-by-field equality between live Zscaler policy and `u_resolved_policy_request.fields`. Not existence-only, not behavioural.
- **Normalization:** per-policy-type normalizer handles array ordering, case-insensitive enums, Zscaler-injected fields ignored. ~20 lines for ZIA URL filter.
- **Retry:** up to 3 attempts, 30s backoff, to absorb Zscaler activation eventual consistency. Then halt.
- **On failure:** SNOW worknote with expected-vs-live diff, status `verification_failed`, Teams notification. **No auto-rollback ever.**

### Observability and activity tracking

State tracking and activity logging are explicitly separated to keep each system focused on what it does well:

| Concern | System | What it answers |
|---|---|---|
| **Current state of each ticket** | SNOW (`u_orchestrator_status` field) | "Where is this ticket right now?" Single source of truth, queryable by SNOW users without any new tools. |
| **Per-ticket activity timeline** | SNOW worknotes (with `[ORCH:<state>]` prefix) + Foundry workflow trace + GitHub Issue comments | "What happened to this specific ticket, in what order?" Each system writes its own events; correlated by `u_orchestrator_run_id`. |
| **Cross-ticket observability and metrics** | Azure Application Insights (auto-instrumented from the Function App, no extra cost) | "Show me all orchestrator runs in the last 24h, group by failure reason" — the operational dashboards and alerting view. |
| **Long-term audit retention** | SNOW (forever, per existing SNOW retention policy) | The audit trail of approvals and changes lives on the SNOW ticket, which has organization-mandated retention. |

No Cosmos DB / Azure SQL / dedicated state store is needed for MVP. We have native logging in every component and no cross-system query needs that aren't met by SNOW + App Insights. A separate state store would be justified only if (a) SNOW API rate limits become a polling bottleneck, (b) cross-ticket analytics dashboards become a primary use case, or (c) the orchestrator needs to function during SNOW outages. None are MVP problems; revisit post-MVP if any of them surface.

### SNOW configuration as code

The SNOW catalog item, custom fields, client scripts, reference tables, and `u_zscaler_policy_locks` table are version-controlled in this repo even though SNOW itself is the runtime. The pattern follows ServiceNow's established CICD model rather than trying to author SNOW configuration purely in code (which is brittle for catalog items and UI elements):

1. SNOW developer designs the catalog item, variables, UI policies, and client scripts in a **dev SNOW instance** using the native SNOW UI.
2. All changes are captured in a named **Update Set** (SNOW's native packaging mechanism — an XML manifest of all modified records).
3. The Update Set is exported as XML and committed to this repo under `orchestration/snow/update-sets/`. PR-reviewed like everything else.
4. On merge to `main`, a GitHub Action calls the SNOW CICD REST API (`POST /api/sn_cicd/update_set/retrieve` → `preview` → `commit`) to deploy the Update Set to the target SNOW instance (test for PRs, prod on `main`).
5. Rollback: revert the PR, push, and the same workflow re-deploys the previous Update Set version. SNOW also supports `back_out` natively via the same CICD API if a faster path is needed.

This gives PR-review on SNOW configuration changes and a Git-anchored history of what's deployed in SNOW, without forcing the SNOW developer to abandon the visual authoring tools they're productive in. The reference table content (URL categories from Zscaler, rule names from the repo) is *not* in the Update Set — it's data, populated by the nightly sync job, not configuration.

### Secrets, identity, trust boundaries

- **Azure Key Vault** is the source of truth for all orchestrator secrets. GitHub Secrets is a thin mirror containing only what GitHub Actions needs (`TF_API_TOKEN`, Copilot creds — the latter managed by GitHub itself).
- **Managed identities everywhere.** Azure Function uses system-assigned MI. Each SDK-authored Foundry agent has its own dedicated MI. GitHub Actions uses OIDC federated credentials to Azure (no static secret).
- **GitHub auth from the orchestrator:** GitHub App scoped to this repo, with `issues: write`, `pull_requests: read`, `actions: read`, `contents: read`. Not a PAT.
- **SNOW auth:** OAuth client credentials preferred, named service account `svc-zscaler-orchestrator`. Password fallback acceptable if SNOW instance constraints require it.
- **Zscaler OneAPI credentials** intentionally duplicated: existing copy in the HCP workspace env vars (for `terraform apply`), new copy in Key Vault (for Foundry MCP reads). Documented and rotated together. Moving the HCP copy would break the unchanged Terraform pipeline.

### Idempotency, concurrency, lifecycle

- **Idempotency at claim time:** Function atomically updates `u_orchestrator_status` from `null` → `processing` (optimistic concurrency on `sys_updated_on`). Two concurrent Function instances cannot both claim the same ticket.
- **Per-rule serialization lock:** acquired at the same atomic step as ticket claim. If lock held, ticket parked in `awaiting_lock`, retried each poll. Released when ticket reaches a terminal state. Stale-lock auto-release at 2 hours.
- **Git merge conflict as backstop** to the lock — defence in depth against bugs in the lock logic.
- **Approval re-verification** happens twice: at Function-claim time (cheap), and as the first node of the intake workflow (authoritative). Any revocation between is honored.

### What the GitHub Issue body looks like (decision-shape, not template)

The Issue body has these structured sections (machine-readable for Copilot, human-readable for reviewers):

- **Source:** SNOW ticket link, CAB link, Foundry run trace link, run UUID.
- **Authoritative spec:** the full `PolicyChangeRequest` JSON in a fenced ```json block.
- **Business context:** free-text justification from SNOW.
- **Conventions to follow:** "Look at sibling files in the target policy folder for naming and structure."
- **Rules for Copilot:** spec is authoritative, transcribe 1:1, choose the filename, run local validators, fix only formatting issues, modify only files under the declared policy folder, do not invent values, do not merge, comment back the PR link.

### Repo additions

- `orchestration/` folder with subfolders for `azure-function/`, `foundry-agents/<agent>/`, `foundry-workflows/`, `snow/` (catalog items, reference table sync scripts, client scripts).
- `.github/ISSUE_TEMPLATE/zia-url-filter-request.md` — used by the intake workflow to create Issues.
- `.github/workflows/orchestration-ci.yml` — Python tests scoped to `orchestration/**` changes only.
- Path-allowlist CI check on Copilot-authored PRs.
- `CODEOWNERS` for `Terraform Scripts/Zscaler/policies/**` requiring human review on out-of-scope changes.
- Existing `zscaler-plan.yml` / `zscaler-apply.yml` workflows **unchanged**.

## Testing Decisions

**What makes a good test here:** exercise behavior at component boundaries (the seams below), not internal call sequences. A test that breaks when you refactor internal helpers without changing external behavior is a bad test. A test that asserts "ticket in `processing` state with missing required field reaches `awaiting_info` and writes worknote" is a good test — it pins behavior the operator and requester actually see.

### Seam 1 — Foundry agent SDK fixtures

- **What:** each SDK-authored agent (`extract_policy_change_request_v1`, `draft_issue_body_v1`) is a function with typed inputs and a structured-JSON output schema.
- **Test shape:** fixture input (a dict modeling a SNOW ticket) → call the agent → assert output JSON shape and key values. Run with `temperature=0` and strict JSON schema enforcement, so output is near-deterministic.
- **Coverage:** happy path, each variant of missing-field, each variant of malformed/ambiguous free text.
- **Prior art in this codebase:** none — this is the first test infrastructure in the repo. Establish the pattern for future agents.

### Seam 2 — Azure Function state machine

- **What:** the state-transition logic is pure given external signals. `(ticket_state_snapshot, snow_response, github_response, hcp_response) → (next_state, side_effects)`.
- **Test shape:** unit tests with fake SNOW/Foundry/GitHub/HCP clients returning canned responses. Assert state transitions and the worknotes that get written.
- **Coverage:** all transitions in the state machine including failure paths and the four operator actions.

### Seam 3 — Foundry workflow contract

- **What:** the workflow YAML is loadable and runnable with mocked MCP tool calls.
- **Test shape:** load workflow, mock all tool responses (SNOW MCP, Zscaler MCP, GitHub MCP) to return fixtures, run workflow with a given input, assert terminal state and the variables written along the way.
- **Coverage:** happy path, approval-revoked, missing-fields, enum-invalid, agent-output-malformed.

### Seam 4 — Live Zscaler tenant (lab)

- **What:** end-to-end against the lab tenant. Only run for genuine pipeline runs and the (deferred) daily smoke test.
- **Test shape:** none in CI for MVP. Manual end-to-end during development against the lab tenant with `CI-TEST-<run_id>-` prefix; nightly teardown removes test policies older than 24 hours.
- **Coverage:** smoke test deferred per Q17; the architecture supports it (just a saved SNOW ticket + cron) without code changes.

### Test pollution mitigation

- All Zscaler policies created by automated tests carry prefix `CI-TEST-<run_id>-`.
- Nightly teardown job: delete any Zscaler policy with that prefix older than 24 hours.
- No production-tenant testing in MVP — single lab tenant only.

## Out of Scope

The following are deliberate non-goals for MVP. They are listed here so that scope-creep requests can be answered with "yes — and that's M2/M3, here's why."

| Out of scope | Why deferred / target phase |
|---|---|
| Other six policy types (ZIA SSL inspection, ZIA locations, all four ZPA types) | M2 — prove the pattern on URL filter, then templated replication |
| Delete operations (any policy type) | M2 — different CAB language, different verification semantics, different Issue template |
| Drift detection / reconciliation with live tenant | M3 — explicitly out per Q3; greenfield only for MVP |
| Brownfield migration (importing pre-existing live policies into the repo) | M3 — explicitly out per Q3 |
| Multi-tenant (prod vs lab) | Post-MVP — when a prod Zscaler tenant exists; designed to be env-var driven |
| Daily scheduled smoke test | Deferred per Q17 — architecture supports it without code changes |
| Behavioural verification (does the rule actually block X) | M2+ per Q12 — field-equality is the MVP bar |
| Auto-rollback on verification failure | **Never** — explicit non-goal per Q12; manual rollback only |
| Custom dashboard / Power BI report | Post-MVP — SNOW operator console is the MVP UI per Q14 |
| Webhook-based SNOW triggering | Post-MVP — polling per Q8, swappable later |
| Hosted (code-based) Foundry agents | Post-MVP — prompt agents via SDK suffice per Q9 |
| Email notifications | Post-MVP — SNOW worknote + Teams suffice per Q12 |
| Evaluations harness in CI | Post-MVP — manual eval during prompt development for MVP |
| Versioning the SNOW catalog item itself | Post-MVP — SNOW's native update sets are sufficient |
| Cross-tenant approval (different CAB for different rule types) | Post-MVP — one CAB process for MVP |
| Stubbed ZPA preview SNOW form | Optional polish; only if SNOW dev has capacity after the real form ships |

## Further Notes

### Critical-path external dependency

**SNOW dev capacity.** The single biggest risk to this MVP is whether the DEMO SNOW team can commit to building the new catalog item, reference tables, custom fields, client scripts, and `u_zscaler_policy_locks` table on the MVP timeline. If unavailable, the MVP fallback is a "fake SNOW" demo (Postman/CSV-driven), which materially weakens the value claim. This dependency must be confirmed before construction starts.

### Operational duplication

Zscaler OneAPI credentials live in both:
1. HCP Terraform workspace env vars (used by `terraform apply` — unchanged).
2. Azure Key Vault (used by Foundry MCP for read-only verification).

This is deliberate — each caller's natural auth model is different and the existing Terraform pipeline must not be disturbed. **Rotation procedure must update both copies in lockstep.** Add to quarterly rotation checklist.

### Architectural lock-in

The Foundry Workflows YAML format is Microsoft Foundry-specific. Migrating orchestration to a different runtime (LangGraph, Step Functions, Temporal) would require rewriting the workflow. The *boundaries* (PolicyChangeRequest schema, MCP tool contracts, SNOW state machine semantics) are portable; the visual orchestration is not. Accepted trade-off for Foundry-native tracing and HIL primitives.

### Doctrines that constrain future changes

These design rules came out of the grilling and should be quoted back when later changes propose violating them:

- **Repo wins.** YAML in `main` is the source of truth. The orchestrator reads live Zscaler only for (a) post-deploy verification, (b) enum-validation lookups during Issue creation. Never for drift reconciliation.
- **SNOW is the state store.** Ticket state lives on the SNOW ticket (`u_orchestrator_status` field). No separate database, no Cosmos DB, no Redis. The activity timeline is reconstructed from SNOW worknotes + Foundry traces + GitHub Issue comments, correlated by `u_orchestrator_run_id`. Cross-ticket dashboards come from Application Insights, not a new state store.
- **CAB sees only requester input plus deterministic enrichment.** No agent (LLM-driven) touches the SNOW ticket before CAB approval. The pre-CAB structured diff is generated by SNOW client script from `(current_yaml, requester_input)` \u2014 deterministic, reproducible, no LLM judgment.
- **Requesters describe intent; the system identifies the rule.** Requesters are not expected to know Zscaler rule names. The Foundry workflow does rule identification from intent + scope grounded on SNOW history and the repo. An optional advanced field exists for power users.
- **The spec is the contract.** `PolicyChangeRequest` JSON, stored immutably on the SNOW ticket, is what verification compares against. Always full desired state, never deltas — same comparator works for Create and Update.
- **Deterministic where it matters.** State transitions, approval verification, field comparison, idempotency, locking — all live in code (Function or workflow logic), not in LLM judgment. LLMs do bounded structured-output tasks only.
- **No auto-rollback. Ever.** Halt + notify on failure; humans decide on revert/accept/fix-forward.
- **Repo as the source of truth for orchestration too.** Workflow YAML, agent code, SNOW catalog item definitions, reference-table sync scripts — all in this repo, PR-reviewed, deployed by CI.

### Linked grilling decisions

This PRD was synthesized from a structured design grilling spanning 18 decisions. Each implementation decision above can be traced back to a specific Q-number for context. The key ones:

- Q4–Q5: agent fills post-CAB; CAB sees only security-material fields
- Q9: thin Function + Foundry Workflows; SDK-authored agents
- Q10 (revised): Foundry → spec, Copilot → implementation
- Q12: field-equality verification; retry-then-halt; no rollback
- Q13: Key Vault + managed identities; minimal GitHub Secrets mirror
- Q14: SNOW as operator console; 4 operator actions
- Q15: Update semantics; spec always full desired state
- Q16: per-rule lock with git-merge backstop
- Q17: single tenant + CI mocking; `CI-TEST-<run_id>-` convention
- Q18: vertical-slice MVP with explicit non-goals
