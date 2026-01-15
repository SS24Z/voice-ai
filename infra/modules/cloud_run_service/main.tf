resource "google_cloud_run_v2_service" "svc" {
  name     = var.name
  location = var.region
  project  = var.project_id
  deletion_protection = false
  template {
    scaling {
      min_instance_count = var.min_instances
      max_instance_count = var.max_instances
    }
    service_account = var.service_account_email
    containers {
      image = var.image
      ports { container_port = try(var.containers[0].port, 8080) }
      dynamic "env" {
        for_each = try(var.containers[0].env, [])
        content {
          name  = env.value.name
          value = try(env.value.value, null)
          value_source {
            secret_key_ref {
              secret  = try(env.value.value_from_secret, null)
              version = "latest"
            }
          }
        }
      }
      resources {
        cpu_idle = true
        limits = {
          cpu    = try(var.containers[0].cpu, "1000m")
          memory = try(var.containers[0].memory, "512Mi")
        }
      }
    }
  }
  ingress = "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER"
  labels  = var.labels
}

output "url" {
  value = google_cloud_run_v2_service.svc.uri
}


