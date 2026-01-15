# As-Built (Phase 0)

Record actual resource IDs and links after apply.

## Projects
- dev: `zircle-ai-dev` (Number: ...)
- staging: `zircle-ai-staging` (Number: ...)
- prod: `zircle-ai-prod` (Number: ...)

## Networking
- VPCs: `zai-<env>-vpc` (self links)
- Subnets: `core`, `services`, `restricted`
- NAT: `zai-<env>-vpc-nat`

## Artifact Registry
- Repo: `zai-<env>` in `asia-south1`

## Secrets
- `openai_api_key`, `twilio_auth`, `jwt_secret`, `db_password`

## Service Accounts
- `sa-rtgw`, `sa-rto`, `sa-sum`

## Cloud Run
- `hello-svc` URL: ... (internal)

## Budgets
- Budget ID: ...
