terraform {
  required_providers {
    zia = {
      source  = "zscaler/zia"
      version = "~> 4.0"
    }
    zpa = {
      source  = "zscaler/zpa"
      version = "~> 4.0"
    }
  }
}

# OneAPI auth: credentials are read from workspace env vars
#   ZSCALER_CLIENT_ID, ZSCALER_CLIENT_SECRET,
#   ZSCALER_VANITY_DOMAIN, ZSCALER_CLOUD
provider "zia" {
  use_legacy_client = false
}

provider "zpa" {
  use_legacy_client = false
}
