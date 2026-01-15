resource "google_artifact_registry_repository" "docker" {
  project       = var.project_id
  location      = var.region
  repository_id = var.repo_name
  format        = "DOCKER"
  description   = "Docker images for ${var.repo_name}"
}

output "repo_id" {
  value = google_artifact_registry_repository.docker.id
}


