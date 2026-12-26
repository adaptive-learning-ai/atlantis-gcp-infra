locals {
  project_id = var.project_id
  region     = var.region
  zone       = var.zone
  domain     = var.domain
}

provider "google" {
  project = local.project_id
  region  = local.region
}

# Service Account for Atlantis
resource "google_service_account" "atlantis" {
  account_id   = "atlantis-sa"
  display_name = "Service Account for Atlantis"
  project      = local.project_id
}

resource "google_project_iam_member" "atlantis_log_writer" {
  role    = "roles/logging.logWriter"
  member  = "serviceAccount:${google_service_account.atlantis.email}"
  project = local.project_id
}

resource "google_project_iam_member" "atlantis_metric_writer" {
  role    = "roles/monitoring.metricWriter"
  member  = "serviceAccount:${google_service_account.atlantis.email}"
  project = local.project_id
}

# VPC Network
resource "google_compute_network" "atlantis" {
  name                    = "atlantis-network"
  auto_create_subnetworks = false
  project                 = local.project_id
}

# Subnetwork
resource "google_compute_subnetwork" "atlantis" {
  name                     = "atlantis-subnet"
  ip_cidr_range            = "10.2.0.0/16"
  region                   = local.region
  network                  = google_compute_network.atlantis.id
  project                  = local.project_id
  private_ip_google_access = true

  log_config {
    aggregation_interval = "INTERVAL_5_SEC"
    flow_sampling        = 0.5
    metadata             = "INCLUDE_ALL_METADATA"
  }
}

# Cloud Router
resource "google_compute_router" "atlantis" {
  name    = "atlantis-router"
  region  = google_compute_subnetwork.atlantis.region
  network = google_compute_network.atlantis.name
  project = local.project_id

  bgp {
    asn = 64514
  }
}

# Cloud NAT for outbound connectivity
resource "google_compute_router_nat" "atlantis" {
  name                               = "atlantis-nat"
  router                             = google_compute_router.atlantis.name
  region                             = google_compute_router.atlantis.region
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"
  project                            = local.project_id
}

# Atlantis Module
module "atlantis" {
  # Local fork of runatlantis/atlantis/gce v4.2.0. Vendored to add lifecycle.ignore_changes
  # on the shared-LB url_map/proxy so `apply` doesn't revert out-of-band routing. See DRIFT.md.
  source     = "./modules/atlantis-gce"
  name       = "atlantis"
  network    = google_compute_network.atlantis.name
  subnetwork = google_compute_subnetwork.atlantis.name
  region     = local.region
  zone       = local.zone
  project    = local.project_id

  # Pin the COS image to the version currently deployed so plan stays clean (no implicit
  # VM roll). Bump this deliberately to pick up patched COS releases. See DRIFT.md.
  machine_image = "projects/cos-cloud/global/images/cos-stable-121-18867-294-68"

  # Pinned: vimi's repo_locks on_apply needs v0.46.0 or later, and `latest` changes the version
  # whenever the VM is recreated. Bump this deliberately. See DRIFT.md.
  image = "ghcr.io/runatlantis/atlantis:v0.50.0"

  service_account = {
    email  = google_service_account.atlantis.email
    scopes = ["cloud-platform"]
  }

  # GitHub App authentication
  env_vars = {
    # Clone a PR only when it changes a project in the repo's atlantis.yaml. Clones stay on the
    # data disk until the PR closes.
    ATLANTIS_SKIP_CLONE_NO_CHANGES = "true"

    # The GitHub App is installed on every repo. Without this, Atlantis comments "not allowlisted"
    # on each new PR outside the allowlist.
    ATLANTIS_SILENCE_ALLOWLIST_ERRORS = "true"

    ATLANTIS_GH_APP_ID         = var.github_app_id
    ATLANTIS_GH_APP_KEY        = var.github_app_key
    ATLANTIS_GH_WEBHOOK_SECRET = var.github_webhook_secret
    ATLANTIS_GH_ORG            = var.github_org
    ATLANTIS_REPO_ALLOWLIST    = var.repo_allowlist
    ATLANTIS_ATLANTIS_URL      = "https://${local.domain}"
    ATLANTIS_REPO_CONFIG_JSON = jsonencode(yamldecode(templatefile("${path.module}/server-atlantis.yaml", {
      destroy_gate_rego = indent(10, trimspace(file("${path.module}/policies/destroy_gate/destroy_gate.rego")))
    })))
    ATLANTIS_WRITE_GIT_CREDS = "true"

    # Required for the `undiverged` plan/apply requirement to function (vimi#492). With the
    # default `branch` strategy, `undiverged` is silently a no-op. See server-atlantis.yaml.
    ATLANTIS_CHECKOUT_STRATEGY = "merge"

    # Fold a PR's earlier plan comments when a new plan is posted, so the live plan is the one on screen.
    ATLANTIS_HIDE_PREV_PLAN_COMMENTS = "true"

    # Run the policy sets in server-atlantis.yaml after every plan, and comment only when one fails.
    ATLANTIS_ENABLE_POLICY_CHECKS = "true"
    ATLANTIS_QUIET_POLICY_CHECKS  = "true"
  }

  domain = local.domain
}

# SSL Policy
resource "google_compute_ssl_policy" "atlantis" {
  name            = "atlantis-ssl-policy"
  profile         = "RESTRICTED"
  min_tls_version = "TLS_1_2"
  project         = local.project_id
}
