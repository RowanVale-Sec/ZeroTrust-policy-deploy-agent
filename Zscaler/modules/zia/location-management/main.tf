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
variable "country" {
  type    = string
  default = "UNITED_STATES"
}
variable "tz" {
  type    = string
  default = "UNITED_STATES_AMERICA_NEW_YORK"
}
variable "auth_required" {
  type    = bool
  default = true
}
variable "ssl_scan_enabled" {
  type    = bool
  default = true
}
variable "xff_forward_enabled" {
  type    = bool
  default = true
}
variable "surrogate_ip" {
  type    = bool
  default = false
}
variable "idle_time_in_minutes" {
  type    = number
  default = 0
}
variable "profile" {
  type    = string
  default = "CORPORATE"
}

# Public egress IPs for the site (each gets a static_ip resource)
variable "public_ips" {
  type    = list(string)
  default = []
}

# Optional VPN credential (FQDN/UFQDN) — provide pre_shared_key via sensitive var
variable "vpn_fqdn" {
  type    = string
  default = ""
}
variable "vpn_pre_shared_key" {
  type      = string
  default   = ""
  sensitive = true
}

resource "zia_traffic_forwarding_static_ip" "this" {
  for_each   = toset(var.public_ips)
  ip_address = each.value
  comment    = "${var.name} - egress"
}

resource "zia_traffic_forwarding_vpn_credentials" "this" {
  count          = var.vpn_fqdn != "" ? 1 : 0
  type           = "UFQDN"
  fqdn           = var.vpn_fqdn
  pre_shared_key = var.vpn_pre_shared_key
  comments       = "${var.name} - VPN"
}

resource "zia_location_management" "this" {
  name                 = var.name
  description          = var.description
  country              = var.country
  tz                   = var.tz
  auth_required        = var.auth_required
  ssl_scan_enabled     = var.ssl_scan_enabled
  xff_forward_enabled  = var.xff_forward_enabled
  surrogate_ip         = var.surrogate_ip
  idle_time_in_minutes = var.idle_time_in_minutes
  profile              = var.profile

  ip_addresses = [for _, v in zia_traffic_forwarding_static_ip.this : v.id]

  dynamic "vpn_credentials" {
    for_each = var.vpn_fqdn != "" ? [zia_traffic_forwarding_vpn_credentials.this[0]] : []
    content {
      id   = vpn_credentials.value.id
      type = vpn_credentials.value.type
    }
  }

  lifecycle {
    precondition {
      condition     = length(var.public_ips) > 0 || var.vpn_fqdn != ""
      error_message = "ZIA location '${var.name}' needs at least one public_ip or a vpn_fqdn; Zscaler rejects locations with no forwarding method."
    }
  }
}

output "id" { value = zia_location_management.this.id }
output "name" { value = zia_location_management.this.name }
