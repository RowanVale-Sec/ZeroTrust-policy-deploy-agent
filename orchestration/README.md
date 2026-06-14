# Orchestration

Code, infrastructure, and ServiceNow configuration for the Zscaler Policy-as-Code Orchestrator.

See [`PRD-zscaler-policy-orchestrator.md`](PRD-zscaler-policy-orchestrator.md) for the design spec, and parent issue [#1201](https://github.com/demo-org/cloudsec-ccm/issues/1201) for the implementation slices.

## Layout

| Folder | Owns | Slice |
|---|---|---|
| [`infra/`](infra/) | Terraform IaC for Azure resources (Function App, Key Vault, App Insights, managed identities, GitHub OIDC) | 1 |
| [`azure-function/`](azure-function/) | Python source for the Azure Function (polling state machine) | 1 skeleton, 3+ logic |
| `foundry-agents/<agent>/` | SDK-authored Foundry agents (version-suffixed names) | 3+ |
| `foundry-workflows/` | Declarative Foundry workflow YAMLs | 3+ |
| `snow/update-sets/` | ServiceNow Update Set XML exports (deployed via SNOW CICD REST API) | 2+ |
| `snow/scripts/` | Reference-table sync scripts (URL categories, rule names) | 10 |
| `tests/` | Python unit + contract tests, scoped to `orchestration/` only | All slices |

## Identity & secret inventory

The PRD doctrine is: **Azure Key Vault is the source of truth for orchestrator secrets. GitHub Secrets is a thin mirror.** All caller-to-caller auth uses managed identities or OIDC federation — no static cloud credentials.

### Azure Key Vault secrets (populated out-of-band; never committed)

| Secret name | Used by | Populated by | Slice |
|---|---|---|---|
| `github-app-private-key` | Foundry workflow / Function (acts as GitHub App) | Operator after GitHub App registration | 1 |
| `snow-oauth-client-id` | Function, Foundry MCP | Operator after SNOW service-account creation | 1 |
| `snow-oauth-client-secret` | Function, Foundry MCP | Operator after SNOW service-account creation | 1 |
| `snow-instance-url` | Function, Foundry MCP, SNOW deploy workflow | Operator | 1 |
| `zscaler-client-id` | Foundry MCP (read-only verification) | Operator (mirrors HCP workspace env var) | 1 |
| `zscaler-client-secret` | Foundry MCP (read-only verification) | Operator (mirrors HCP workspace env var) | 1 |
| `zscaler-vanity-domain` | Foundry MCP, sync jobs | Operator (mirrors HCP workspace env var) | 1 |
| `zscaler-cloud` | Foundry MCP, sync jobs | Operator (mirrors HCP workspace env var) | 1 |
| `teams-webhook-url` | Function (failure notifications) | Operator after Power Automate flow created | 7 |

### GitHub Actions Secrets (identifiers used by OIDC federation — not authentication material on their own)

| Secret name | Value | Why it's safe in GitHub Secrets |
|---|---|---|
| `AZURE_CLIENT_ID` | Application (client) ID of the Entra app for OIDC federation | Public-ish identifier; the federation trust does the actual auth |
| `AZURE_TENANT_ID` | DEMO Entra tenant ID | Public per-tenant identifier |
| `AZURE_SUBSCRIPTION_ID` | Lab Azure subscription ID | Public per-subscription identifier |
| `TF_API_TOKEN` | HCP Terraform Cloud token (already exists for `zscaler-plan.yml` / `zscaler-apply.yml`) | Unchanged — reused for orchestration workspace |

The Entra app's federated credential trusts pushes to `main`, PRs to `main`, and the `production` environment under `demo-org/cloudsec-ccm`. No static secret crosses GitHub.

### GitHub App scopes

Registered against `demo-org/cloudsec-ccm`:
- `issues: write` (intake workflow creates Issues)
- `pull_requests: read` (Function detects PR merged)
- `actions: read` (Function detects HCP apply succeeded)
- `contents: read` (Foundry workflow reads policy YAML for rule identification, slice 5)

## Bootstrap order

1. Provision Azure resources via Terraform (`infra/`). See [`infra/README.md`](infra/README.md).
2. Register the GitHub App in the `demo-org` org; upload private key to Key Vault as `github-app-private-key`.
3. Create SNOW service account `svc-zscaler-orchestrator`; upload OAuth creds to Key Vault.
4. Mirror Zscaler OneAPI creds from the HCP `zscaler-dev` workspace into Key Vault (do not move — they stay in HCP for the existing pipeline).
5. Add the three `AZURE_*` identifiers to GitHub Actions Secrets.
6. Verify wiring by running the `orchestration-ci.yml` smoke step.
