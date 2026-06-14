resource "azurerm_key_vault" "this" {
  name                = "kv-${var.name_prefix}-${var.environment}-${random_string.suffix.result}"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tenant_id           = data.azurerm_client_config.current.tenant_id
  sku_name            = "standard"

  rbac_authorization_enabled    = true
  public_network_access_enabled = true
  purge_protection_enabled      = false
  soft_delete_retention_days    = 7

  tags = local.tags
}

# Lets the human bootstrapper upload the GitHub App private key, SNOW OAuth creds, etc.
resource "azurerm_role_assignment" "kv_bootstrap_admin" {
  scope                = azurerm_key_vault.this.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = var.bootstrap_admin_principal_id
}

# Function App reads secrets at runtime.
resource "azurerm_role_assignment" "kv_function_read" {
  scope                = azurerm_key_vault.this.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_linux_function_app.this.identity[0].principal_id
}

# GitHub Actions (OIDC-federated SP) reads secrets during the snow-deploy and
# reference-sync workflows in later slices.
resource "azurerm_role_assignment" "kv_github_actions_read" {
  scope                = azurerm_key_vault.this.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azuread_service_principal.github_oidc.object_id
}
