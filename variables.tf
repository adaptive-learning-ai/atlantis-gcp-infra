variable "project_id" {
  description = "GCP project ID"
  type        = string
}

variable "region" {
  description = "GCP region"
  type        = string
  default     = "us-central1"
}

variable "zone" {
  description = "GCP zone"
  type        = string
  default     = "us-central1-a"
}

variable "domain" {
  description = "Domain for Atlantis (without https://)"
  type        = string
}

variable "github_app_id" {
  description = "GitHub App ID"
  type        = string
}

variable "github_app_key" {
  description = "GitHub App private key (PEM format)"
  type        = string
  sensitive   = true
}

variable "github_webhook_secret" {
  description = "GitHub webhook secret"
  type        = string
  sensitive   = true
}

variable "github_org" {
  description = "GitHub organization name"
  type        = string
}

variable "repo_allowlist" {
  description = "Repositories Atlantis can operate on, comma separated. List only repos that contain Terraform: Atlantis clones every open PR of an allowed repo. See DRIFT.md."
  type        = string
  default     = "github.com/adaptive-learning-ai/vimi,github.com/adaptive-learning-ai/adaptive-analytics,github.com/adaptive-learning-ai/atlantis-gcp-infra"
}
