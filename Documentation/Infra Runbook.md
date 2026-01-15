# Infra Runbook (Phase 0)

## Prereqs
- GCP org and billing set up; permissions to create projects and IAM.
- GitHub OIDC Workload Identity Provider configured (org-level or repo-level).

## Initialize Terraform (staging)
```bash
cd infra/envs/staging
terraform init -backend-config=../backend/staging-backend.hcl
terraform plan
```

## Apply (staging)
```bash
cd infra/envs/staging
terraform apply -auto-approve
```

## Secrets loading (example)
- After SAs are created, add values via GCP console/CLI for:
  - `openai_api_key`, `twilio_auth`, `jwt_secret`, `db_password`

## CI Workload Identity
- Set `WI_PROVIDER` GitHub secret to the full resource name.
- Service Account: `tf-admin@zircle-ai-staging.iam.gserviceaccount.com` with minimal roles.

## Rollback
- Use `terraform destroy` per env for mis-applied changes.
- Prefer `terraform state rm` for orphaned resources when necessary.

## Naming
- Project ids: `zircle-ai-<env>`
- Artifact Registry repos: `zai-<env>` in `asia-south1`
- VPC: `zai-<env>-vpc`
