locals {
  # Each block loads every *.yaml under the corresponding policy folder and
  # produces a map keyed by the file basename (which becomes the resource key).
  zia_url_filtering = {
    for f in fileset("${var.policies_root}/zia/url-filtering", "*.yaml") :
    trimsuffix(f, ".yaml") => yamldecode(file("${var.policies_root}/zia/url-filtering/${f}"))
  }

  zia_ssl_inspection = {
    for f in fileset("${var.policies_root}/zia/ssl-inspection", "*.yaml") :
    trimsuffix(f, ".yaml") => yamldecode(file("${var.policies_root}/zia/ssl-inspection/${f}"))
  }

  zia_locations = {
    for f in fileset("${var.policies_root}/zia/locations", "*.yaml") :
    trimsuffix(f, ".yaml") => yamldecode(file("${var.policies_root}/zia/locations/${f}"))
    if try(yamldecode(file("${var.policies_root}/zia/locations/${f}")).enabled, true)
  }

  zpa_segment_groups = {
    for f in fileset("${var.policies_root}/zpa/segment-groups", "*.yaml") :
    trimsuffix(f, ".yaml") => yamldecode(file("${var.policies_root}/zpa/segment-groups/${f}"))
    if try(yamldecode(file("${var.policies_root}/zpa/segment-groups/${f}")).enabled, true)
  }

  zpa_server_groups = {
    for f in fileset("${var.policies_root}/zpa/server-groups", "*.yaml") :
    trimsuffix(f, ".yaml") => yamldecode(file("${var.policies_root}/zpa/server-groups/${f}"))
    if try(yamldecode(file("${var.policies_root}/zpa/server-groups/${f}")).enabled, true)
  }

  zpa_app_segments = {
    for f in fileset("${var.policies_root}/zpa/app-segments", "*.yaml") :
    trimsuffix(f, ".yaml") => yamldecode(file("${var.policies_root}/zpa/app-segments/${f}"))
    if try(yamldecode(file("${var.policies_root}/zpa/app-segments/${f}")).enabled, true)
  }

  zpa_access_rules = {
    for f in fileset("${var.policies_root}/zpa/access-rules", "*.yaml") :
    trimsuffix(f, ".yaml") => yamldecode(file("${var.policies_root}/zpa/access-rules/${f}"))
    if try(yamldecode(file("${var.policies_root}/zpa/access-rules/${f}")).enabled, true)
  }
}
