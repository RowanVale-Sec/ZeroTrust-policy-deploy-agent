module "zpa_segment_groups" {
  source   = "../modules/zpa/segment-group"
  for_each = local.zpa_segment_groups

  name        = each.value.name
  description = try(each.value.description, "")
  enabled     = try(each.value.enabled, true)
}

module "zpa_server_groups" {
  source   = "../modules/zpa/server-group"
  for_each = local.zpa_server_groups

  name                    = each.value.name
  description             = try(each.value.description, "")
  enabled                 = try(each.value.enabled, true)
  dynamic_discovery       = try(each.value.dynamic_discovery, false)
  server_ids              = try(each.value.server_ids, [])
  new_servers             = try(each.value.new_servers, [])
  app_connector_group_ids = each.value.app_connector_group_ids
}
