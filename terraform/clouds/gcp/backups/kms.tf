data "google_project" "this" {}

# Required via docs: https://cloud.google.com/storage/docs/encryption/using-customer-managed-keys
#
# Use iam_member, not iam_binding: a binding owns the role's full member list for
# the project, so the backups and unas-backups workspaces kept removing each
# other's members. Both grant this same member; destroying either one revokes it.
resource "google_project_iam_member" "gcs_kms" {
  project = data.google_project.this.project_id
  role    = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
  member  = "serviceAccount:service-${data.google_project.this.number}@gs-project-accounts.iam.gserviceaccount.com"
}

# Forget the old binding without destroying it. A destroy would revoke the role
# from every member. Safe to delete this block once it has been applied.
removed {
  from = google_project_iam_binding.kms_crypto_key_encrypter_decrypter

  lifecycle {
    destroy = false
  }
}

resource "google_kms_key_ring" "keyring" {
  name     = "backups-keyring"
  location = "us-central1"
}

resource "google_kms_crypto_key" "backups" {
  name            = "backups-key"
  key_ring        = google_kms_key_ring.keyring.id
  rotation_period = "63113904s" # 2 years

  lifecycle {
    prevent_destroy = true
  }
}


