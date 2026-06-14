# Orchestration infrastructure (Terraform)

Provisions the Azure resources and Entra/OIDC identity for the Zscaler Policy-as-Code Orchestrator (slice 1 of [#1201](https://github.com/demo-org/cloudsec-ccm/issues/1201)).

## What this provisions

- Resource group `rg-zsorch-dev` (lab subscription).
- Azure Function App (Linux Consumption, Python 3.11) with system-assigned managed identity.
- Storage account (Function runtime requirement).
- Key Vault (RBAC authorization model, no access policies).
- Log Analytics workspace + Application Insights wired to the Function.
- Entra application + service principal for GitHub Actions OIDC federation, scoped Contributor to the resource group only.
- Role assignments:
  - Function MI → `Key Vault Secrets User` on the vault.
  - GitHub OIDC SP → `Key Vault Secrets User` on the vault.
  - GitHub OIDC SP → `Contributor` on the resource group.
  - `var.bootstrap_admin_principal_id` → `Key Vault Secrets Officer` (so the operator can upload secrets after `terraform apply`).

## What this does NOT provision

- The Microsoft Foundry hub / agent service — provisioned in slice 3 when first used.
- The GitHub App — registered manually in the `demo-org` org (see acceptance criteria on parent issue).
- The SNOW service account — created manually in SNOW.
- Any Key Vault secrets — populated out-of-band by the operator post-provision.

## Backend

HCP Terraform Cloud, organisation `demo-zscaler`, project `zscaler-iac`, workspace `zscaler-orchestrator-dev` (sibling to the existing `zscaler-dev` policy workspace — separate state, separate blast radius). The workspace must exist before first run (created via HCP UI or `terraform login` + `terraform init -create`).

## Bootstrap

Prerequisites:
- `az login` against the lab subscription as a user with Owner or User Access Administrator on the target subscription (needed to create role assignments).
- `terraform login app.terraform.io` and a workspace token with write access to `zscaler-orchestrator-dev`.

Run:

```sh
cd orchestration/infra
terraform init
terraform plan -var bootstrap_admin_principal_id="$(az ad signed-in-user show --query id -o tsv)"
terraform apply -var bootstrap_admin_principal_id="$(az ad signed-in-user show --query id -o tsv)"
```

For an HCP-managed apply, set `TF_VAR_bootstrap_admin_principal_id` as a workspace variable instead.

After apply succeeds, copy the four outputs labelled `github_secret_*` into GitHub Actions Secrets at the repo level:
- `AZURE_CLIENT_ID`
- `AZURE_TENANT_ID`
- `AZURE_SUBSCRIPTION_ID`

Then populate Key Vault secrets per [`../README.md`](../README.md#azure-key-vault-secrets-populated-out-of-band-never-committed).

## Variables of interest

| Variable | Default | Notes |
|---|---|---|
| `environment` | `dev` | One of `dev` / `test` / `prod`. |
| `location` | `westeurope` | Azure region for all resources. |
| `name_prefix` | `zsorch` | Resource name prefix. |
| `github_repo` | `demo-org/cloudsec-ccm` | Trusted repo for OIDC. |
| `github_oidc_subjects` | `main` branch + `pull_request` | Federation subjects allowed to assume the SP. |
| `bootstrap_admin_principal_id` | (required) | Object ID of the operator running `terraform apply`. |

## Destroy

`terraform destroy` is safe in the lab. Key Vault soft-delete retains secrets for 7 days; purge from Azure Portal if you intend to re-provision under the same name immediately.
