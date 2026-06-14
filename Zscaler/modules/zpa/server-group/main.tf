terraform {
  required_providers {
    zpa = {
      source  = "zscaler/zpa"
      version = ">= 4.0"
    }
  }
}

variable "name" { type = string }
variable "description" {
  type    = string
  default = ""
}
variable "enabled" {
  type    = bool
  default = true
}
variable "dynamic_discovery" {
  type    = bool
  default = false
}

# Either supply existing server IDs, or define new servers inline as
# { name, address, app_server_group_ids? }
variable "server_ids" {
  type    = list(string)
  default = []
}
variable "new_servers" {
  type    = list(object({ name = string, address = string, description = optional(string) }))
  default = []
}
variable "app_connector_group_ids" { type = list(string) }

resource "zpa_application_server" "this" {
  for_each    = { for s in var.new_servers : s.name => s }
  name        = each.value.name
  address     = each.value.address
  description = try(each.value.description, "")
  enabled     = true
}

resource "zpa_server_group" "this" {
  name              = var.name
  description       = var.description
  enabled           = var.enabled
  dynamic_discovery = var.dynamic_discovery

  app_connector_groups {
    id = var.app_connector_group_ids
  }

  servers {
    id = concat(
      var.server_ids,
      [for k, s in zpa_application_server.this : s.id],
    )
  }
}

output "id" { value = zpa_server_group.this.id }
output "name" { value = zpa_server_group.this.name }
