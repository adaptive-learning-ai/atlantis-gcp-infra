terraform {
  required_version = ">= 1.0.0"

  backend "gcs" {
    bucket = "vimi-preprod-terraform-state"
    prefix = "atlantis-infra"
  }
}
