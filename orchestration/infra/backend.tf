terraform {
  required_version = ">= 1.6.0"

  cloud {
    organization = "demo-zscaler"

    workspaces {
      project = "zscaler-iac"
      name    = "zscaler-orchestrator-dev"
    }
  }
}
