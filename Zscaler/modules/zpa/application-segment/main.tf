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
variable "health_reporting" {
  type    = string
  default = "ON_ACCESS"
}
variable "bypass_type" {
  type    = string
  default = "NEVER"
}
variable "is_cname_enabled" {
  type    = bool
  default = true
}
variable "tcp_port_ranges" {
  type    = list(string)
  default = [] # e.g. ["443","443"]
}
variable "udp_port_ranges" {
  type    = list(string)
  default = []
}
variable "domain_names" { type = list(string) }
variable "segment_group_id" { type = string }
variable "server_group_ids" { type = list(string) }

resource "zpa_application_segment" "this" {
  name             = var.name
  description      = var.description
  enabled          = var.enabled
  health_reporting = var.health_reporting
  bypass_type      = var.bypass_type
  is_cname_enabled = var.is_cname_enabled
  tcp_port_ranges  = var.tcp_port_ranges
  udp_port_ranges  = var.udp_port_ranges
  domain_names     = var.domain_names
  segment_group_id = var.segment_group_id

  server_groups {
    id = var.server_group_ids
  }
}

output "id" { value = zpa_application_segment.this.id }
output "name" { value = zpa_application_segment.this.name }
