resource "google_secret_manager_secret" "secrets" {
  for_each  = var.secrets
  project   = var.project_id
  secret_id = each.key
  replication {
    user_managed {
      replicas { location = "asia-south1" }
    }
  }
}

resource "google_secret_manager_secret_version" "initial" {
  for_each    = { for k, v in var.secrets : k => v if length(trimspace(v)) > 0 }
  secret      = google_secret_manager_secret.secrets[each.key].id
  secret_data = each.value
}

locals {
  secret_accessor_pairs = flatten([
    for secret_key in keys(var.secrets) : [
      for accessor in var.accessors : {
        secret_key = secret_key
        accessor   = accessor
      }
    ]
  ])
}

resource "google_secret_manager_secret_iam_member" "accessors" {
  for_each = { for p in local.secret_accessor_pairs : "${p.secret_key}:${p.accessor}" => p }
  project  = var.project_id
  secret_id = each.value.secret_key
  role     = "roles/secretmanager.secretAccessor"
  member   = "serviceAccount:${each.value.accessor}"
  depends_on = [google_secret_manager_secret.secrets]
}

output "secret_ids" {
  value = [for k, s in google_secret_manager_secret.secrets : s.id]
}


