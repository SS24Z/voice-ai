Here’s an **engineering-ready Terraform scaffold** your DevOps team can copy-paste into a repo and start filling in. It covers **projects, networking, IAM, secrets, Cloud Run services, Cloud SQL (Postgres+Timescale), Redis, Pub/Sub, Dataflow, BigQuery, Firebase Hosting, Cloud Armor/WAF, API Gateway, Monitoring/Alerting, Budgets**, and per-env overlays.

I’ve included:

* A **folder tree** (monorepo style with env overlays)
* **Module list** with inputs/outputs (contracts)
* **Naming conventions**
* **Backends & state**
* **Example `main.tf`** per env
* **Example service module** (Cloud Run)
* **Makefile & workflow** snippets (optional)

---

# 1) Folder Tree (copy this layout)

```
infra/
  README.md
  versions.tf
  providers.tf
  globals.tf          # org/project-wide locals (labels, naming)
  backend/
    prod-backend.hcl
    staging-backend.hcl
    dev-backend.hcl
  envs/
    prod/
      main.tf
      variables.tf
      terraform.tfvars
      outputs.tf
    staging/
      main.tf
      variables.tf
      terraform.tfvars
      outputs.tf
    dev/
      main.tf
      variables.tf
      terraform.tfvars
      outputs.tf
  modules/
    project/
    network/
    dns/
    cloud_armor/
    api_gateway/
    artifact_registry/
    secret_manager/
    service_account/
    iam_bindings/
    cloud_run_service/
    cloud_sql_postgres/
    memorystore_redis/
    pubsub/
    dataflow_job/
    bigquery/
    firebase_hosting/
    scheduler_job/
    monitoring/
    logging_sinks/
    budgets/
```

> If you prefer **Terragrunt**, keep the same modules and mirror envs in `live/` with `terragrunt.hcl`. The contracts below remain valid.

---

# 2) Naming Conventions

```
project_id     = "zircle-ai-${var.env}"
region         = "asia-south1"
location       = "asia-south1"
resource_name  = "zai-${var.env}-${var.component}-${var.short}"
labels = {
  env     = var.env
  app     = "zircle-ai"
  owner   = "platform"
  cost    = var.cost_center
}
```

Short codes (consistent across modules):

* `rto` (realtime orchestrator)
* `rtgw` (realtime gateway)
* `lead` (lead/CRM svc)
* `cmp` (compliance)
* `sum` (summarizer worker)
* `sch` (scheduler/handoff)
* `ana` (analytics)
* `abx` (experiment/A-B)
* `adm` (admin-ui)
* `nlb` (api-gw)
* `waf` (cloud-armor)
* `sql` (postgres)
* `rds` (redis)
* `df`  (dataflow)
* `bq`  (bigquery)
* `ps`  (pubsub)
* `sek` (secrets)

---

# 3) Terraform Backends & State

`infra/backend/*-backend.hcl`

```hcl
bucket         = "tfstate-zircle-spark"
prefix         = "state/${env}/"
impersonate_service_account = "tf-admin@zircle-ai-prod.iam.gserviceaccount.com"
```

**Initialize:**

```bash
terraform init -backend-config=../backend/staging-backend.hcl
```

> State isolation: one state per env. Locking via GCS default works; you can add dynamo-style locking only if you switch to AWS backend (not needed here).

---

# 4) Providers & Versions

`infra/versions.tf`

```hcl
terraform {
  required_version = ">= 1.8.0"
  required_providers {
    google  = { source = "hashicorp/google",  version = "~> 5.40" }
    google-beta = { source = "hashicorp/google-beta", version = "~> 5.40" }
    random  = { source = "hashicorp/random", version = "~> 3.6" }
    null    = { source = "hashicorp/null", version = "~> 3.2" }
  }
}
```

`infra/providers.tf`

```hcl
provider "google" {
  project = var.project_id
  region  = var.region
}

provider "google-beta" {
  project = var.project_id
  region  = var.region
}
```

---

# 5) Module Contracts (inputs/outputs)

## 5.1 project/

* **Creates**: project, APIs enablement, default quotas where possible.
* **Inputs**: `project_id`, `billing_account`, `apis` (list), `labels`
* **Outputs**: `project_id`

## 5.2 network/

* **Creates**: VPC, subnets (`core`, `services`, `restricted`), Cloud NAT, routes, firewall.
* **Inputs**: `project_id`, `vpc_name`, `subnets`, `firewall_rules`
* **Outputs**: `vpc_self_link`, `subnet_ids`

## 5.3 cloud_armor/

* **Creates**: WAF policy (rate-limit, geo, IP allowlist for Twilio webhooks).
* **Inputs**: `project_id`, `policy_name`, `rules`
* **Outputs**: `policy_name`

## 5.4 api_gateway/

* **Creates**: API Gateway + OpenAPI spec with JWT auth; backend Cloud Run integrations.
* **Inputs**: `project_id`, `gateway_name`, `openapi_spec_path`, `labels`
* **Outputs**: `gateway_url`

## 5.5 artifact_registry/

* **Creates**: Regional Docker repo.
* **Inputs**: `project_id`, `region`, `repo_name`
* **Outputs**: `repo_id`

## 5.6 secret_manager/

* **Creates**: secrets + IAM bindings; optional rotation schedule.
* **Inputs**: `project_id`, `secrets = { name = value }`, `accessors = [sa_emails]`
* **Outputs**: `secret_ids`

## 5.7 service_account/

* **Creates**: service account; optional key disabled (recommended).
* **Inputs**: `project_id`, `name`, `display_name`
* **Outputs**: `email`

## 5.8 iam_bindings/

* **Binds**: roles to SAs/users at project/resource level.
* **Inputs**: `project_id`, `bindings = [{role, members}]`
* **Outputs**: n/a

## 5.9 cloud_run_service/

* **Creates**: Cloud Run svc with min instances, CPU/mem, VPC connector, WAF.
* **Inputs**: `project_id`, `name`, `image`, `region`, `env`, `min_instances`, `max_instances`, `ingress="internal-and-cloud-load-balancing"`, `service_account_email`, `vpc_connector`, `containers = [{port, env, cpu, memory}]`, `labels`
* **Outputs**: `url`, `service_id`

## 5.10 cloud_sql_postgres/

* **Creates**: Postgres HA instance (PITR), DB, IAM db auth.
* **Inputs**: `project_id`, `instance_name`, `region`, `tier`, `storage_gb`, `enable_pitr`, `database_flags`, `db_name`, `users = [{name}]`, `authorized_networks` (prefer private IP)
* **Outputs**: `connection_name`, `db_self_link`

## 5.11 memorystore_redis/

* **Creates**: Redis (HA), private service connect.
* **Inputs**: `project_id`, `name`, `region`, `tier`, `memory_size_gb`, `authorized_network`
* **Outputs**: `host`, `port`

## 5.12 pubsub/

* **Creates**: topics, subs, dead-letter policies.
* **Inputs**: `project_id`, `topics = [{name, labels}]`, `subscriptions = [{name, topic, ack_deadline, dead_letter_topic}]`
* **Outputs**: `topic_ids`, `sub_ids`

## 5.13 dataflow_job/

* **Creates**: regional Flex template deployment (for redaction/analytics).
* **Inputs**: `project_id`, `name`, `template_gcs_path`, `parameters`, `service_account_email`, `network`, `subnetwork`
* **Outputs**: `job_name`

## 5.14 bigquery/

* **Creates**: dataset(s), tables (partitioned/clustered).
* **Inputs**: `project_id`, `datasets = [{dataset_id, location}]`, `tables = [{dataset_id, table_id, schema, partitioning, clustering}]`
* **Outputs**: `dataset_ids`, `table_ids`

## 5.15 firebase_hosting/

* **Creates**: hosting site, channel, domain mapping.
* **Inputs**: `project_id`, `site_id`, `channel_id`
* **Outputs**: `hosting_url`

## 5.16 scheduler_job/

* **Creates**: Cloud Scheduler jobs for retries/retention.
* **Inputs**: `project_id`, `name`, `schedule`, `http_target = {url, oidc_sa_email, body}`
* **Outputs**: `job_id`

## 5.17 monitoring/

* **Creates**: uptime checks, SLOs, alert policies, notification channels (Slack/Webhook).
* **Inputs**: `project_id`, `channels`, `slos`, `alert_policies`
* **Outputs**: `policy_ids`

## 5.18 logging_sinks/

* **Creates**: log sinks to BigQuery/GCS (audit/ops).
* **Inputs**: `project_id`, `sinks = [{name, destination, filter}]`
* **Outputs**: `sink_ids`

## 5.19 budgets/

* **Creates**: Cloud Billing budgets + alerts.
* **Inputs**: `project_id`, `budget_amount`, `thresholds = [0.5, 0.8, 1.0]`, `notification_channel`
* **Outputs**: `budget_id`

---

# 6) Example: envs/staging/main.tf (glue the modules)

```hcl
terraform {
  backend "gcs" {}
}

variable "env"        { type = string }
variable "project_id" { type = string }
variable "region"     { type = string }
variable "billing_account" { type = string }

locals {
  labels = { env = var.env, app = "zircle-ai", owner = "platform" }
}

module "project" {
  source          = "../../modules/project"
  project_id      = var.project_id
  billing_account = var.billing_account
  apis            = ["run.googleapis.com","compute.googleapis.com","servicenetworking.googleapis.com",
                     "sqladmin.googleapis.com","cloudbuild.googleapis.com","pubsub.googleapis.com",
                     "secretmanager.googleapis.com","monitoring.googleapis.com","logging.googleapis.com"]
  labels          = local.labels
}

module "network" {
  source     = "../../modules/network"
  project_id = var.project_id
  vpc_name   = "zai-${var.env}-vpc"
  subnets = [
    { name = "core",      cidr = "10.10.0.0/20", region = var.region },
    { name = "services",  cidr = "10.10.16.0/20", region = var.region },
    { name = "restricted",cidr = "10.10.32.0/20", region = var.region }
  ]
  firewall_rules = [
    { name="allow-health", protocol="tcp", ports=["80","443"], source_ranges=["130.211.0.0/22","35.191.0.0/16"] }
  ]
}

module "artifact_registry" {
  source     = "../../modules/artifact_registry"
  project_id = var.project_id
  region     = var.region
  repo_name  = "zai-${var.env}"
}

module "sql" {
  source         = "../../modules/cloud_sql_postgres"
  project_id     = var.project_id
  instance_name  = "zai-${var.env}-sql"
  region         = var.region
  tier           = "db-custom-2-7680"
  storage_gb     = 100
  enable_pitr    = true
  db_name        = "app"
  users          = [{ name = "app_user" }]
}

module "redis" {
  source            = "../../modules/memorystore_redis"
  project_id        = var.project_id
  name              = "zai-${var.env}-rds"
  region            = var.region
  tier              = "STANDARD_HA"
  memory_size_gb    = 5
}

module "pubsub" {
  source     = "../../modules/pubsub"
  project_id = var.project_id
  topics = [
    { name = "call.events.raw" },
    { name = "call.events.semantic" },
    { name = "lead.lifecycle" },
    { name = "analytics.ingest" }
  ]
  subscriptions = [
    { name="sum-worker-sub", topic="call.events.semantic", ack_deadline=30 }
  ]
}

# --- service accounts
module "sa_rtgw" { source="../../modules/service_account" project_id=var.project_id name="sa-rtgw" display_name="Realtime Gateway" }
module "sa_rto"  { source="../../modules/service_account" project_id=var.project_id name="sa-rto"  display_name="Realtime Orchestrator" }
module "sa_sum"  { source="../../modules/service_account" project_id=var.project_id name="sa-sum"  display_name="Summarizer Worker" }

# --- secrets (placeholder names; values injected later)
module "secrets" {
  source     = "../../modules/secret_manager"
  project_id = var.project_id
  secrets = {
    "openai_api_key"  = ""
    "twilio_auth"     = ""
    "jwt_secret"      = ""
    "db_password"     = ""
  }
  accessors = [
    module.sa_rtgw.email,
    module.sa_rto.email,
    module.sa_sum.email
  ]
}

# --- cloud run services
module "svc_rtgw" {
  source                = "../../modules/cloud_run_service"
  project_id            = var.project_id
  name                  = "rtgw"
  image                 = "REGION-docker.pkg.dev/${var.project_id}/zai-${var.env}/rtgw:latest"
  region                = var.region
  min_instances         = 3
  max_instances         = 200
  service_account_email = module.sa_rtgw.email
  containers = [{
    port   = 8080
    env = [
      { name="OPENAI_API_KEY", value_from_secret="openai_api_key" },
      { name="REDIS_HOST", value = module.redis.host },
      { name="REDIS_PORT", value = tostring(module.redis.port) }
    ]
    cpu    = "1000m"
    memory = "1024Mi"
  }]
  labels = local.labels
}

module "svc_rto" {
  source                = "../../modules/cloud_run_service"
  project_id            = var.project_id
  name                  = "rto"
  image                 = "REGION-docker.pkg.dev/${var.project_id}/zai-${var.env}/rto:latest"
  region                = var.region
  min_instances         = 3
  max_instances         = 200
  service_account_email = module.sa_rto.email
  containers = [{
    port=8080
    env = [
      { name="DB_CONN", value = module.sql.connection_name },
      { name="PUBSUB_TOPIC", value="call.events.semantic" }
    ]
    cpu="1000m"
    memory="1024Mi"
  }]
  labels = local.labels
}

module "svc_sum" {
  source                = "../../modules/cloud_run_service"
  project_id            = var.project_id
  name                  = "summarizer"
  image                 = "REGION-docker.pkg.dev/${var.project_id}/zai-${var.env}/summarizer:latest"
  region                = var.region
  min_instances         = 0
  max_instances         = 100
  service_account_email = module.sa_sum.email
  containers = [{
    port=8080
    env = [
      { name="OPENAI_API_KEY", value_from_secret="openai_api_key" }
    ]
    cpu="500m"
    memory="512Mi"
  }]
  labels = local.labels
}

# monitoring/alerts/budgets (examples)
module "monitoring" {
  source     = "../../modules/monitoring"
  project_id = var.project_id
  slos = [{
    name        = "turn-latency-slo"
    display     = "Realtime Turn Latency p95"
    objective   = 0.995
    metric_type = "custom.googleapis.com/rt_turn_latency_p95"
  }]
  alert_policies = [{
    name        = "turn-latency-high"
    condition   = "metric['rt_turn_latency_p95'] > 400 for 10m"
    channels    = ["slack://devops-alerts"]
  }]
}
```

`envs/staging/variables.tf`

```hcl
variable "env"             { default = "staging" }
variable "project_id"      { default = "zircle-ai-staging" }
variable "region"          { default = "asia-south1" }
variable "billing_account" {}
```

---

# 7) Example: modules/cloud_run_service (minimal)

`modules/cloud_run_service/main.tf`

```hcl
resource "google_cloud_run_v2_service" "svc" {
  name     = var.name
  location = var.region
  project  = var.project_id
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
        for_each = var.containers[0].env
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
```

`modules/cloud_run_service/variables.tf`

```hcl
variable "project_id" {}
variable "region" {}
variable "name" {}
variable "image" {}
variable "service_account_email" {}
variable "min_instances" { default = 0 }
variable "max_instances" { default = 100 }
variable "containers" {
  type = list(object({
    port = number
    env  = list(object({
      name             = string
      value            = optional(string)
      value_from_secret= optional(string)
    }))
    cpu    = optional(string)
    memory = optional(string)
  }))
}
variable "labels" { type = map(string) }
```

---

# 8) Example: modules/cloud_sql_postgres (essentials)

* Creates instance + db + user (prefer IAM DB Auth, but password var included for bootstrap).
* Attach via private service connect.

(Implement with `google_sql_database_instance`, `google_sql_database`, `google_sql_user` and optional `google_service_networking_connection` for private IP.)

---

# 9) Example: modules/monitoring (policy sketch)

* Use `google_monitoring_alert_policy`, `google_monitoring_notification_channel`,
  `google_monitoring_slo`.

Pseudo-inputs:

```hcl
variable "slos" {
  type = list(object({
    name        = string
    display     = string
    objective   = number
    metric_type = string
  }))
}
variable "alert_policies" {
  type = list(object({
    name      = string
    condition = string # your MQL/threshold rule
    channels  = list(string)
  }))
}
```

---

# 10) CI/CD Glue (optional but handy)

**Makefile**

```makefile
ENV ?= staging
BACKEND=backend/$(ENV)-backend.hcl

init:
\tcd envs/$(ENV) && terraform init -backend-config=../$(BACKEND)

plan:
\tcd envs/$(ENV) && terraform plan

apply:
\tcd envs/$(ENV) && terraform apply -auto-approve

destroy:
\tcd envs/$(ENV) && terraform destroy
```

**GitHub Actions snippet (`.github/workflows/infra.yml`)**

```yaml
name: Terraform Apply Staging
on:
  push:
    branches: [ "main" ]
    paths: [ "infra/**" ]
jobs:
  tf-apply-staging:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: hashicorp/setup-terraform@v3
        with: { terraform_version: 1.8.5 }
      - name: Auth GCP
        uses: google-github-actions/auth@v2
        with:
          workload_identity_provider: ${{ secrets.WI_PROVIDER }}
          service_account: tf-admin@zircle-ai-staging.iam.gserviceaccount.com
      - name: Terraform Init
        working-directory: infra/envs/staging
        run: terraform init -backend-config=../backend/staging-backend.hcl
      - name: Terraform Plan
        working-directory: infra/envs/staging
        run: terraform plan -input=false
      - name: Terraform Apply
        if: github.ref == 'refs/heads/main'
        working-directory: infra/envs/staging
        run: terraform apply -input=false -auto-approve
```

---

# 11) What DevOps does first (1–2 days)

1. **Create repo** `infra` with the tree above.
2. Fill `envs/*/terraform.tfvars`:

   * `project_id`, `billing_account`, `region = "asia-south1"`, `env`, `cost_center`.
3. Enable **Workload Identity Federation** for CI.
4. Run `make init && make apply` in **dev** env.
5. Hook **Artifact Registry** into your app CI so images push to `REGION-docker.pkg.dev/...`.
6. Deploy **three core services** via `cloud_run_service`: `rtgw`, `rto`, `summarizer`.
7. Add **secrets** (OpenAI, Twilio, JWT, DB) values into Secret Manager.

---

# 12) Guardrails & Gotchas

* **Private IP** for Cloud SQL & Redis; **no public IPs**.
* Cloud Run services set to **“internal and Cloud LB”**; expose only via **API Gateway + WAF**.
* **Minimum instances** set (≥3) for `rtgw` and `rto` to avoid cold starts.
* **Region-pinned** to `asia-south1` for data residency.
* **Budgets** + alerts in `budgets/` applied **before** prod rollout.
* **Log sinks** to BigQuery (audit) **must** be in place before granting playback permissions.

