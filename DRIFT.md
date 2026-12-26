# Shared Load Balancer — drift notes & how it's handled

Status: **RESOLVED 2026-06-04** — `terraform plan` is clean (`No changes`), `apply` is safe.

## Background
The `runatlantis/atlantis/gce` module deploys Atlantis behind its *own* dedicated LB. On
**2026-02-03** the LB was turned into a **shared ingress** out-of-band (no Terraform stack
owns these — verified against all state buckets in the project):

- SSL cert `atlantis-dashboards` (`atlantis.heyvimi.com` + `dashboards.heyvimi.com`) bound to
  the `atlantis` HTTPS proxy, replacing the single-domain module cert.
- url_map `atlantis` gained host rule `dashboards.heyvimi.com` → `streamlit-dashboards-backend`,
  and path rule `/events`, `/events/*` → `atlantis-webhooks`.

The module cannot express any of this (its cert is hardcoded to `[var.domain]`; its url_map
host/path rules only switch on with IAP). So stock `plan` wanted to **revert** the shared
routing — which would have broken the dashboards site and webhook delivery.

## Resolution
1. **Vendored** the module to `./modules/atlantis-gce/` (copy of v4.2.0) and pointed the root
   `module "atlantis"` `source` at it. Identical content ⇒ all 25 resource addresses unchanged
   (no `moved` blocks, no state surgery).
2. Added `lifecycle { ignore_changes = ... }` in the fork so Terraform leaves the out-of-band
   shared routing alone:
   - `google_compute_url_map.default`        → `ignore_changes = [host_rule, path_matcher]`
   - `google_compute_target_https_proxy.default` → `ignore_changes = [ssl_certificates]`
3. **Pinned** the COS image (`machine_image = projects/cos-cloud/global/images/cos-stable-121-18867-294-68`)
   to the currently-deployed version, so the `cos-stable` family advancing no longer forces an
   implicit instance-template replace / VM roll.
4. Migrated state to a versioned GCS backend:
   `gs://terraform-tests-476508-tf-state` prefix `atlantis-gcp-infra`
   (versioning + UBLA + public-access-prevention enforced, no public IAM).

## Things to remember
- **Allow only repos that contain Terraform** (`repo_allowlist` in `variables.tf`). Atlantis clones
  every PR of an allowed repo and keeps the clone until the PR closes. On 2026-12-26 a `*` allowlist
  filled the 50 GB data disk and every plan failed with "no space left on device".
- **Delete a repo's clones before removing it from the allowlist.** Atlantis ignores PR-closed events
  from repos that are not allowed, so it never cleans up the clones it already has. They are in
  `.atlantis/repos/<org>/<repo>` on the data disk.
- The dashboards/webhooks objects (`atlantis-dashboards` cert, `atlantis-webhooks`,
  `streamlit-dashboards-backend` + its NEG) are intentionally **NOT managed here**. If you ever
  need Terraform to own the shared LB, the path is: extract url_map/proxy/cert out of the module
  into the root config and import those objects (bigger refactor).
- Because of `ignore_changes`, Terraform will **not** detect or correct future hand-edits to the
  url_map host/path rules or the proxy cert. Manage those changes deliberately.
- **Bump the COS image manually** to pick up patched releases (update `machine_image`). Removing
  the pin reverts to "always latest cos-stable" (re-introduces periodic VM rolls).
- **Bump the Atlantis image manually** (update `image` in `main.tf`). It is pinned to a version
  tag because the module default is `latest`, which pulls whatever is current each time the VM is
  recreated. vimi's `repo_locks: on_apply` needs v0.46.0 or later: earlier versions release an
  apply's lock when the PR is planned again.
- **Start a new Atlantis image locally before applying it**, with the `ATLANTIS_*` settings from
  `main.tf` and a dummy GitHub login. CI only plans, so it cannot catch a server that exits at
  startup. v0.50.0 did that on 2026-12-26 because `ATLANTIS_DEFAULT_TF_VERSION` was not set.
- The local fork no longer receives upstream module updates automatically; re-vendor + re-apply
  the two lifecycle blocks + comments when you want a newer module version.
