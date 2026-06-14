module "zia_url_filtering" {
  source   = "../modules/zia/url-filtering-rule"
  for_each = local.zia_url_filtering

  name             = each.value.name
  description      = try(each.value.description, "")
  order            = each.value.order
  rank             = try(each.value.rank, 7)
  state            = try(each.value.state, "ENABLED")
  action           = each.value.action
  protocols        = try(each.value.protocols, ["ANY_RULE"])
  url_categories   = try(each.value.url_categories, [])
  request_methods  = try(each.value.request_methods, [])
  user_agent_types = try(each.value.user_agent_types, [])
  locations        = try(each.value.locations, [])
  groups           = try(each.value.groups, [])
  departments      = try(each.value.departments, [])
  users            = try(each.value.users, [])
}
