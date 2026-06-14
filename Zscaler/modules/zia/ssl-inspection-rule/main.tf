terraform {
  required_providers {
    zia = {
      source  = "zscaler/zia"
      version = ">= 4.0"
    }
  }
}

variable "name" { type = string }
variable "description" {
  type    = string
  default = ""
}
variable "order" { type = number }
variable "rank" {
  type    = number
  default = 7
}
variable "state" {
  type    = string
  default = "ENABLED"
}
variable "action" {
  type    = string
  default = "DO_NOT_DECRYPT"
}
variable "road_warrior_for_kerberos" {
  type    = bool
  default = false
}
variable "url_categories" {
  type    = list(string)
  default = []
}
variable "cloud_applications" {
  type    = list(string)
  default = []
}
variable "platforms" {
  type    = list(string)
  default = []
}
variable "user_agent_types" {
  type    = list(string)
  default = []
}
variable "source_ip_groups" {
  type    = list(number)
  default = []
}
variable "locations" {
  type    = list(number)
  default = []
}
variable "groups" {
  type    = list(number)
  default = []
}
variable "users" {
  type    = list(number)
  default = []
}

resource "zia_ssl_inspection_rules" "this" {
  name        = var.name
  description = var.description
  order       = var.order
  rank        = var.rank
  state       = var.state
  action {
    type = var.action

    dynamic "do_not_decrypt_sub_actions" {
      for_each = var.action == "DO_NOT_DECRYPT" ? [1] : []
      content {
        bypass_other_policies                 = true
        block_ssl_traffic_with_no_sni_enabled = true
      }
    }
  }
  road_warrior_for_kerberos = var.road_warrior_for_kerberos
  url_categories            = var.url_categories
  cloud_applications        = var.cloud_applications
  platforms                 = var.platforms
  user_agent_types          = var.user_agent_types

  dynamic "source_ip_groups" {
    for_each = length(var.source_ip_groups) > 0 ? [1] : []
    content {
      id = var.source_ip_groups
    }
  }
  dynamic "locations" {
    for_each = length(var.locations) > 0 ? [1] : []
    content {
      id = var.locations
    }
  }
  dynamic "groups" {
    for_each = length(var.groups) > 0 ? [1] : []
    content {
      id = var.groups
    }
  }
  dynamic "users" {
    for_each = length(var.users) > 0 ? [1] : []
    content {
      id = var.users
    }
  }
}

output "id" { value = zia_ssl_inspection_rules.this.id }
