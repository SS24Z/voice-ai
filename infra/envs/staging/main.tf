terraform {
  backend "gcs" {}
}

locals {
  labels = {
    env   = var.env
    app   = "zircle-ai"
    owner = "platform"
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}

provider "google-beta" {
  project = var.project_id
  region  = var.region
}

module "project_services" {
  source     = "../../modules/project_services"
  project_id = var.project_id
}

module "network" {
  source     = "../../modules/network"
  project_id = var.project_id
  vpc_name   = "zai-${var.env}-vpc"
  subnets = [
    { name = "core",       cidr = "10.10.0.0/20",  region = var.region },
    { name = "services",   cidr = "10.10.16.0/20", region = var.region },
    { name = "restricted", cidr = "10.10.32.0/20", region = var.region }
  ]
  firewall_rules = [
    { name = "allow-health", protocol = "tcp", ports = ["80", "443"], source_ranges = ["130.211.0.0/22", "35.191.0.0/16"] }
  ]
}

module "artifact_registry" {
  source     = "../../modules/artifact_registry"
  project_id = var.project_id
  region     = var.region
  repo_name  = "zai-${var.env}"
}

module "sa_rtgw" {
  source       = "../../modules/service_account"
  project_id   = var.project_id
  name         = "sa-rtgw"
  display_name = "Realtime Gateway"
}
module "sa_rto" {
  source       = "../../modules/service_account"
  project_id   = var.project_id
  name         = "sa-rto"
  display_name = "Realtime Orchestrator"
}
module "sa_sum" {
  source       = "../../modules/service_account"
  project_id   = var.project_id
  name         = "sa-sum"
  display_name = "Summarizer Worker"
}

module "secrets" {
  source     = "../../modules/secret_manager"
  project_id = var.project_id
  secrets = {
    openai_api_key = ""
    twilio_auth    = ""
    jwt_secret     = ""
    db_password    = ""
  }
  accessors = [
    module.sa_rtgw.email,
    module.sa_rto.email,
    module.sa_sum.email
  ]
}

module "hello_svc" {
  source                = "../../modules/cloud_run_service"
  project_id            = var.project_id
  region                = var.region
  name                  = "hello-svc"
  image                 = "asia-south1-docker.pkg.dev/${var.project_id}/zai-${var.env}/hello:latest"
  min_instances         = 1
  max_instances         = 10
  service_account_email = module.sa_rtgw.email
  containers = [{
    port   = 8080
    env    = []
    cpu    = "500m"
    memory = "512Mi"
  }]
  labels = local.labels
}

module "budget" {
  source          = "../../modules/budgets"
  billing_account = var.billing_account
  project_id      = var.project_id
  budget_amount   = 500
}


