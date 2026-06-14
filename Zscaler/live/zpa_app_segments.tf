module "zpa_app_segments" {
  source   = "../modules/zpa/application-segment"
  for_each = local.zpa_app_segments

  name             = each.value.name
  description      = try(each.value.description, "")
  enabled          = try(each.value.enabled, true)
  health_reporting = try(each.value.health_reporting, "ON_ACCESS")
  bypass_type      = try(each.value.bypass_type, "NEVER")
  is_cname_enabled = try(each.value.is_cname_enabled, true)
  tcp_port_ranges  = try(each.value.tcp_port_ranges, [])
  udp_port_ranges  = try(each.value.udp_port_ranges, [])
  domain_names     = each.value.domain_names

  # Reference segment/server groups by their YAML key so policy authors
  # never need to paste numeric IDs from the console.
  segment_group_id = module.zpa_segment_groups[each.value.segment_group].id
  server_group_ids = [for k in each.value.server_groups : module.zpa_server_groups[k].id]
}
