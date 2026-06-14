module "zia_ssl_inspection" {
  source   = "../modules/zia/ssl-inspection-rule"
  for_each = local.zia_ssl_inspection

  name               = each.value.name
  description        = try(each.value.description, "")
  order              = each.value.order
  rank               = try(each.value.rank, 7)
  state              = try(each.value.state, "ENABLED")
  action             = try(each.value.action, "DO_NOT_DECRYPT")
  url_categories     = try(each.value.url_categories, [])
  cloud_applications = try(each.value.cloud_applications, [])
  platforms          = try(each.value.platforms, [])
  user_agent_types   = try(each.value.user_agent_types, [])
  source_ip_groups   = try(each.value.source_ip_groups, [])
  locations          = try(each.value.locations, [])
  groups             = try(each.value.groups, [])
  users              = try(each.value.users, [])
}
