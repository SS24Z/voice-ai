resource "google_service_account" "sa" {
  project      = var.project_id
  account_id   = var.name
  display_name = var.display_name
  disabled     = false
}

output "email" {
  value = google_service_account.sa.email
}


