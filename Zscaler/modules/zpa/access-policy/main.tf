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
variable "action" {
  type    = string
  default = "ALLOW" # ALLOW | DENY
}
variable "operator" {
  type    = string
  default = "AND"
}
variable "rule_order" {
  type    = number
  default = 1
}
variable "policy_set_id" { type = string } # data.zpa_policy_type.access_policy.id

# Generic conditions: each item = { object_type, operator, lhs?, values }
variable "conditions" {
  type = list(object({
    operator = string
    operands = list(object({
      object_type = string
      lhs         = optional(string)
      values      = list(string)
    }))
  }))
  default = []
}

resource "zpa_policy_access_rule" "this" {
  name          = var.name
  description   = var.description
  action        = var.action
  operator      = var.operator
  rule_order    = var.rule_order
  policy_set_id = var.policy_set_id

  dynamic "conditions" {
    for_each = var.conditions
    content {
      operator = conditions.value.operator
      dynamic "operands" {
        for_each = flatten([
          for operand in conditions.value.operands : [
            for value in operand.values : {
              object_type = operand.object_type
              lhs         = try(operand.lhs, null)
              rhs         = value
            }
          ]
        ])
        content {
          object_type = operands.value.object_type
          lhs         = operands.value.lhs
          rhs         = operands.value.rhs
        }
      }
    }
  }
}

output "id" { value = zpa_policy_access_rule.this.id }
