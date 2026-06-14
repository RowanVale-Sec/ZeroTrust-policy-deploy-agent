data "zpa_policy_type" "access" {
  count       = length(local.zpa_access_rules) > 0 ? 1 : 0
  policy_type = "ACCESS_POLICY"
}

module "zpa_access_rules" {
  source   = "../modules/zpa/access-policy"
  for_each = local.zpa_access_rules

  name          = each.value.name
  description   = try(each.value.description, "")
  action        = try(each.value.action, "ALLOW")
  operator      = try(each.value.operator, "AND")
  rule_order    = try(each.value.rule_order, 1)
  policy_set_id = data.zpa_policy_type.access[0].id
  conditions    = try(each.value.conditions, [])
}
