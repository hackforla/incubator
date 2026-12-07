variable "azure_pguser" {
  type        = string
  default     = null
  description = "Login the postgresql.azure provider connects to the shared Azure PostgreSQL server as. Unset (CI): the server's admin. Contributors running plan locally set terraform_plan."
}

variable "azure_pgpassword" {
  type        = string
  default     = null
  sensitive   = true
  description = "Password for azure_pguser. Unset (CI): the admin password Terraform generated and holds in state."
}
