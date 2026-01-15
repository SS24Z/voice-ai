resource "google_compute_network" "vpc" {
  name                    = var.vpc_name
  project                 = var.project_id
  auto_create_subnetworks = false
}

resource "google_compute_subnetwork" "subnets" {
  for_each                 = { for s in var.subnets : s.name => s }
  name                     = each.value.name
  ip_cidr_range            = each.value.cidr
  region                   = each.value.region
  project                  = var.project_id
  network                  = google_compute_network.vpc.id
  private_ip_google_access = true
}

resource "google_compute_router" "nat_router" {
  name    = "${var.vpc_name}-router"
  region  = var.subnets[0].region
  network = google_compute_network.vpc.name
  project = var.project_id
}

resource "google_compute_router_nat" "nat" {
  name                               = "${var.vpc_name}-nat"
  router                             = google_compute_router.nat_router.name
  region                             = google_compute_router.nat_router.region
  project                            = var.project_id
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"
}

resource "google_compute_firewall" "rules" {
  for_each    = { for r in var.firewall_rules : r.name => r }
  name        = each.key
  project     = var.project_id
  network     = google_compute_network.vpc.name
  direction   = "INGRESS"
  source_ranges = each.value.source_ranges

  allow {
    protocol = each.value.protocol
    ports    = each.value.ports
  }
}

output "vpc_self_link" {
  value = google_compute_network.vpc.self_link
}


