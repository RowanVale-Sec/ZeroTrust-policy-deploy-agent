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

resource "zpa_segment_group" "this" {
  name        = var.name
  description = var.description
  enabled     = var.enabled
}

output "id" { value = zpa_segment_group.this.id }
output "name" { value = zpa_segment_group.this.name }
