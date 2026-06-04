terraform {
  required_version = ">= 1.0.0"

  backend "gcs" {
    bucket = "terraform-tests-476508-tf-state"
    prefix = "atlantis-gcp-infra"
  }
}
