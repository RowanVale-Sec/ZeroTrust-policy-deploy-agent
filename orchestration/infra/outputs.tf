output "resource_group_name" {
  description = "Resource group containing all orchestrator infrastructure."
  value       = azurerm_resource_group.this.name
}

output "key_vault_name" {
  description = "Key Vault holding all orchestrator runtime secrets."
  value       = azurerm_key_vault.this.name
}

output "key_vault_uri" {
  description = "Key Vault URI (used as KEY_VAULT_URI app setting on the Function)."
  value       = azurerm_key_vault.this.vault_uri
}

output "function_app_name" {
  description = "Azure Function App that runs the polling state machine."
  value       = azurerm_linux_function_app.this.name
}

output "function_app_principal_id" {
  description = "Object ID of the Function's system-assigned managed identity."
  value       = azurerm_linux_function_app.this.identity[0].principal_id
}

output "application_insights_connection_string" {
  description = "App Insights connection string."
  value       = azurerm_application_insights.this.connection_string
  sensitive   = true
}

# Values to copy into GitHub Actions Secrets for OIDC.
output "github_secret_AZURE_CLIENT_ID" {
  description = "Set as GitHub Actions secret AZURE_CLIENT_ID."
  value       = azuread_application.github_oidc.client_id
}

output "github_secret_AZURE_TENANT_ID" {
  description = "Set as GitHub Actions secret AZURE_TENANT_ID."
  value       = data.azurerm_client_config.current.tenant_id
}

output "github_secret_AZURE_SUBSCRIPTION_ID" {
  description = "Set as GitHub Actions secret AZURE_SUBSCRIPTION_ID."
  value       = data.azurerm_client_config.current.subscription_id
}
