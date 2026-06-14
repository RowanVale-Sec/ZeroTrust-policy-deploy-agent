data "azurerm_client_config" "current" {}

locals {
  base_name = "${var.name_prefix}-${var.environment}"
  tags      = merge(var.tags, { environment = var.environment })
}

resource "random_string" "suffix" {
  length  = 5
  upper   = false
  numeric = true
  special = false
}

resource "azurerm_resource_group" "this" {
  name     = "rg-${local.base_name}"
  location = var.location
  tags     = local.tags
}
