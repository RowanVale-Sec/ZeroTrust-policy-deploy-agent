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
variable "action" { type = string } # ALLOW | BLOCK | CAUTION | ISOLATE
variable "protocols" {
  type    = list(string)
  default = ["ANY_RULE"]
}
variable "url_categories" {
  type    = list(string)
  default = []
}
variable "request_methods" {
  type    = list(string)
  default = []
}
variable "user_agent_types" {
  type    = list(string)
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
variable "departments" {
  type    = list(number)
  default = []
}
variable "users" {
  type    = list(number)
  default = []
}

resource "zia_url_filtering_rules" "this" {
  name             = var.name
  description      = var.description
  order            = var.order
  rank             = var.rank
  state            = var.state
  action           = var.action
  protocols        = var.protocols
  url_categories   = var.url_categories
  request_methods  = var.request_methods
  user_agent_types = var.user_agent_types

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
  dynamic "departments" {
    for_each = length(var.departments) > 0 ? [1] : []
    content {
      id = var.departments
    }
  }
  dynamic "users" {
    for_each = length(var.users) > 0 ? [1] : []
    content {
      id = var.users
    }
  }
}

output "id" { value = zia_url_filtering_rules.this.id }
output "name" { value = zia_url_filtering_rules.this.name }
