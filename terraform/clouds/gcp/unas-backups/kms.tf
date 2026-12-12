data "google_project" "this" {}

# Add encryptorDecrypter role to GCS Storage SA
#
# Use iam_member, not iam_binding: a binding owns the role's full member list for
# the project, so the backups and unas-backups workspaces kept removing each
# other's members. Both grant this same member; destroying either one revokes it.
resource "google_project_iam_member" "gcs_kms" {
  project = data.google_project.this.project_id
  role    = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
  member  = "serviceAccount:service-${data.google_project.this.number}@gs-project-accounts.iam.gserviceaccount.com"
}

# Add encryptorDecrypter role to backup SA
resource "google_project_iam_member" "kms" {
  for_each = module.backups

  project = data.google_project.this.project_id
  role    = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
  member  = "serviceAccount:${each.value.service_account.email}"
}
