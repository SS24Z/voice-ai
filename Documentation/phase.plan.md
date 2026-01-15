<!-- 1f9a1fd4-efac-4346-bb63-b7642c561c60 cc3ba346-7c85-4900-9e16-5d7d9fb3a075 -->
# Phase 0 — Platform Bootstrapping Plan

### Objectives

- **Stand up foundations**: projects, IAM, networks, Terraform state, CI identity, and secrets.
- **Scaffold infra-as-code** matching `Documentation/Terraform scaffold.md` with per-env overlays.
- **Enable container deploys**: Artifact Registry + a private Cloud Run placeholder service.
- **Add guardrails**: budgets, minimal monitoring/logging, baseline security controls.
- **Document runbooks** so DevOps can operate and hand off to Phase 1 quickly.

### Scope

- **In-scope**: Terraform baseline repo, GCP projects (`dev`,`staging`,`prod`), VPC+subnets, NAT, Artifact Registry, Secret Manager, service accounts & IAM, CI Workload Identity Federation, private Cloud Run placeholder service (no business logic), baseline monitoring/logging, budgets, and documentation.
- **Out-of-scope**: Business services (RTO, RT Gateway, CRM), database schema/migrations, Pub/Sub topics, Dataflow templates, Firebase Hosting, API Gateway/WAF policies, full SLOs and dashboards (stub only). These land in Phase 1+.

### Assumptions

- GCP org and billing account exist; access to create projects and IAM.
- GitHub org available for repos and secrets; Slack channel exists for alerts later.
- Primary region: `asia-south1` per documentation.

### Deliverables

- `Documentation/Phase 0 - Bootstrapping Plan.md` (this plan, plus final As-Built notes on completion)
- New repo (or monorepo folder) `infra/` with:
- Terraform backends, providers, versions, globals, modules skeleton, and `envs/{dev,staging,prod}`.
- Example `cloud_run_service` module working with a private “hello” container.
- GitHub Actions workflow for infra apply (staging) with Workload Identity Federation.
- GCP resources:
- Projects: `zircle-ai-dev`, `zircle-ai-staging`, `zircle-ai-prod`.
- VPC with subnets `core`, `services`, `restricted`; Cloud NAT.
- Artifact Registry (regional) `zai-<env>`.
- Secret Manager placeholders (OpenAI, Twilio, JWT, db_password).
- Service accounts per service placeholder (rtgw, rto, summarizer).
- Cloud Run placeholder service (`hello-svc`) with ingress limited to internal/LB.
- Cloud Billing budgets and alert thresholds.
- Minimal runbooks in `Documentation/` (init/apply, CI auth, secrets load, rollback).

### Implementation Steps

1) Repos and Branching

- Create `infra` repo/folder with README and governance (branch protection, CODEOWNERS optional).
- Decide monorepo vs split; default to separate `infra` repo.

2) Terraform Baseline (scaffold per docs)

- Create `infra/` tree as in scaffold with `backend/*.hcl`, `envs/{dev,staging,prod}`, and `modules/*`.
- Add `versions.tf`, `providers.tf`, `globals.tf` (naming/labels), and sample `envs/staging/main.tf` gluing minimal modules (project, network, artifact_registry, secret_manager, service_account, cloud_run_service).

3) Backend State & Initialization

- Create GCS bucket for state (e.g., `tfstate-zircle-spark`) and `*-backend.hcl` files with env prefixes.
- Initialize `envs/dev` first; validate `terraform plan`.

4) GCP Projects, APIs, and IAM

- Create projects per env and link billing account.
- Enable APIs: `run, compute, servicenetworking, sqladmin (future), cloudbuild, pubsub (future), secretmanager, monitoring, logging, artifactregistry`.
- Create platform admin SA for Terraform impersonation; restrict roles to least privilege.

5) Networking Baseline

- Provision VPC `zai-<env>-vpc` with subnets `core`, `services`, `restricted` in `asia-south1`.
- Add Cloud NAT for egress; firewall for health checks and minimal intra-service traffic.

6) Artifact Registry

- Create regional repo `zai-<env>` in `asia-south1`; grant CI and runtime SAs push/pull.

7) Secret Manager & Service Accounts

- Create SAs: `sa-rtgw`, `sa-rto`, `sa-sum` (placeholders) and bind minimal roles.
- Create empty secrets `openai_api_key`, `twilio_auth`, `jwt_secret`, `db_password`; grant accessor SAs read.

8) CI/CD Identity & Infra Workflow

- Configure GitHub → GCP Workload Identity Federation for `infra` workflow.
- Add `.github/workflows/infra.yml` to init/plan/apply for `staging` on `main` merges.

9) Placeholder Cloud Run Service (Private)

- Build and push a tiny `hello` container to Artifact Registry.
- Deploy via Terraform `cloud_run_service` module as `hello-svc`, `min_instances=1`, `ingress=internal-and-cloud-load-balancing`.
- Verify service URL is not public; accessible only through internal LB (to be added later).

10) Monitoring/Logging & Cost Guardrails (Baseline)

- Create Cloud Billing budget with thresholds 50/80/100% and notification channel placeholder.
- Set up basic Monitoring policies (uptime check not required yet) and a Logging sink plan (no sink if BQ not ready).

11) Documentation & Runbooks

- Add `Documentation/Infra Runbook.md` with: bootstrap steps, CI auth steps, secret loading, rollback, and naming.
- Add `Documentation/As-Built (Phase 0).md` template to capture resource IDs/links after apply.

### Acceptance Criteria

- Terraform states initialized for `dev` and `staging`; a `plan` and `apply` succeed in `dev`.
- GCP projects exist with required APIs enabled; VPC and NAT present; firewall rules applied.
- Artifact Registry exists; a test image is pushed successfully by CI.
- Secret Manager secrets created; SAs have read access as specified.
- `hello-svc` runs on Cloud Run with private ingress; resolves health on internal path.
- GitHub Actions infra workflow completes plan/apply with WIF (no long-lived keys).
- Budget alerts configured; basic monitoring policies created.
- Documentation updated with runbooks and As-Built notes.

### Timeline (3–5 days)

- Day 1: Repos, Terraform scaffold, backend state; create projects & enable APIs.
- Day 2: Networking, Artifact Registry, secrets, SAs; WIF wired.
- Day 3: Placeholder service build/deploy; budgets; docs and handoff.
- Buffer (Days 4–5): Org policy tweaks, IAM least-privilege polish, review.

### Risks & Mitigations

- Org policy blocks (ingress, SA impersonation): request explicit exceptions; pre-validate with `lint` plan.
- IAM scope drift: codify bindings in `iam_bindings` module; PR reviews required.
- Cost creep: budgets now; nightly auto-shutdown added in Phase 1 for non-prod.

### What This Unlocks (Phase 1)

- Deploy the realtime loop (Gateway + RTO) behind API Gateway/WAF; add Redis/SQL, Pub/Sub, and SLO dashboards.

### To-dos

- [ ] Create infra repo/folder and README with governance
- [ ] Scaffold infra tree with env overlays and modules
- [ ] Create GCS bucket and backend HCL; init dev/staging
- [ ] Create GCP projects, link billing, enable core APIs
- [ ] Provision VPC, subnets, NAT, firewall as Terraform
- [ ] Create regional Artifact Registry and IAM
- [ ] Create service accounts and bind least-privilege IAM
- [ ] Create Secret Manager secrets and grant accessors
- [ ] Configure GitHub WIF and infra workflow
- [ ] Build/push hello image and deploy Cloud Run via TF
- [ ] Configure Cloud Billing budget thresholds
- [ ] Write runbooks and As-Built templates in Documentation