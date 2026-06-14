module "zia_locations" {
  source   = "../modules/zia/location-management"
  for_each = local.zia_locations

  name                 = each.value.name
  description          = try(each.value.description, "")
  country              = try(each.value.country, "UNITED_STATES")
  tz                   = try(each.value.tz, "UNITED_STATES_AMERICA_NEW_YORK")
  auth_required        = try(each.value.auth_required, true)
  ssl_scan_enabled     = try(each.value.ssl_scan_enabled, true)
  xff_forward_enabled  = try(each.value.xff_forward_enabled, true)
  surrogate_ip         = try(each.value.surrogate_ip, false)
  idle_time_in_minutes = try(each.value.idle_time_in_minutes, 0)
  profile              = try(each.value.profile, "CORPORATE")
  public_ips           = try(each.value.public_ips, [])
  vpn_fqdn             = try(each.value.vpn_fqdn, "")
  # NEVER store the PSK in YAML — wire it from a workspace-sensitive var
  # if the location uses VPN. Left empty here on purpose.
  vpn_pre_shared_key = ""
}
