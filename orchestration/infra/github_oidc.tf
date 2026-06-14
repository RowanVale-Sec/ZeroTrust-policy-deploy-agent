# Entra application + service principal trusted by GitHub Actions via OIDC.
# Used by orchestration-ci.yml and later by snow-deploy.yml, snow-reference-sync.yml, etc.
# No client secret is ever issued; auth happens entirely via the federated credential.

resource "azuread_application" "github_oidc" {
  display_name = "sp-github-oidc-${local.base_name}"
  owners       = [data.azurerm_client_config.current.object_id]
}

resource "azuread_service_principal" "github_oidc" {
  client_id = azuread_application.github_oidc.client_id
  owners    = [data.azurerm_client_config.current.object_id]
}

resource "azuread_application_federated_identity_credential" "github" {
  for_each = {
    for s in var.github_oidc_subjects : replace(replace(s, ":", "-"), "/", "-") => s
  }

  application_id = azuread_application.github_oidc.id
  display_name   = each.key
  description    = "Trust GitHub Actions subject ${each.value}"
  audiences      = ["api://AzureADTokenExchange"]
  issuer         = "https://token.actions.githubusercontent.com"
  subject        = each.value
}

# Scope the SP to the orchestration resource group only. No subscription-wide rights.
resource "azurerm_role_assignment" "github_oidc_contributor" {
  scope                = azurerm_resource_group.this.id
  role_definition_name = "Contributor"
  principal_id         = azuread_service_principal.github_oidc.object_id
}
