resource "google_artifact_registry_repository_iam_member" "reader" {
  for_each  = toset(var.readers)
  location  = var.location
  repository = var.repo_name
  role      = "roles/artifactregistry.reader"
  member    = "serviceAccount:${each.value}"
}


