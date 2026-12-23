variable "project_id" {
  type        = string
  description = "Target GCP project ID where starter resources will be provisioned."
}

variable "region" {
  type        = string
  description = "GCP region for subnets, Cloud Router, Cloud NAT, and static NAT IP."
  default     = "us-central1"
}

variable "zone" {
  type        = string
  description = "GCP zone for the private application VM."
  default     = "us-central1-a"
}

variable "github_repository_id" {
  type        = string
  description = "Numeric GitHub repository ID permitted to authenticate via WIF."
  validation {
    condition     = can(regex("^[0-9]+$", var.github_repository_id))
    error_message = "Use the numeric GitHub repository ID."
  }
}

variable "github_owner_id" {
  type        = string
  description = "Numeric GitHub organization or user owner ID permitted to authenticate via WIF."
  validation {
    condition     = can(regex("^[0-9]+$", var.github_owner_id))
    error_message = "Use the numeric GitHub owner ID."
  }
}

variable "prefix" {
  type        = string
  description = "Resource name prefix (5 to 20 lowercase alphanumeric characters or hyphens)."
  default     = "zt-lab"
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{3,18}[a-z0-9]$", var.prefix))
    error_message = "Use 5 to 20 lowercase GCP name characters."
  }
}
