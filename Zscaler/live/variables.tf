variable "environment" {
  description = "Target environment tag applied to descriptions / names"
  type        = string
  default     = "dev"
}

variable "policies_root" {
  description = "Path to the policies/ directory relative to this root module"
  type        = string
  default     = "../policies"
}
