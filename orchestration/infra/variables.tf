variable "environment" {
  description = "Environment name. Used in resource naming and tags."
  type        = string
  default     = "dev"
  validation {
    condition     = contains(["dev", "test", "prod"], var.environment)
    error_message = "environment must be one of: dev, test, prod."
  }
}

variable "location" {
  description = "Azure region for all resources."
  type        = string
  default     = "westeurope"
}

variable "name_prefix" {
  description = "Short prefix for resource names. Globally-unique resources append a random suffix."
  type        = string
  default     = "zsorch"
  validation {
    condition     = can(regex("^[a-z0-9]{3,10}$", var.name_prefix))
    error_message = "name_prefix must be 3-10 lowercase alphanumeric characters."
  }
}

variable "github_repo" {
  description = "GitHub repo trusted by the OIDC federation, in 'owner/name' form."
  type        = string
  default     = "demo-org/cloudsec-ccm"
}

variable "github_oidc_subjects" {
  description = <<-EOT
    Federated identity subjects that may obtain Azure tokens via OIDC.
    Format: 'repo:<owner>/<name>:<claim>' where <claim> is one of:
      ref:refs/heads/<branch>, environment:<name>, pull_request, etc.
  EOT
  type        = list(string)
  default = [
    "repo:demo-org/cloudsec-ccm:ref:refs/heads/main",
    "repo:demo-org/cloudsec-ccm:pull_request",
  ]
}

variable "bootstrap_admin_principal_id" {
  description = <<-EOT
    Object (principal) ID of the human user or group that bootstraps Key Vault secrets.
    Granted 'Key Vault Secrets Officer' so the operator can upload secrets after provisioning.
    Find with: az ad signed-in-user show --query id -o tsv  (or for a group: az ad group show).
  EOT
  type        = string
}

variable "tags" {
  description = "Tags applied to every resource."
  type        = map(string)
  default = {
    application = "zscaler-policy-orchestrator"
    managed_by  = "terraform"
    repo        = "demo-org/cloudsec-ccm"
    slice       = "1-foundation"
  }
}
