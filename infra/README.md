# Infra

Terraform baseline for zircle-ai. Use env overlays under `envs/` and backend configs under `backend/`.

Quickstart:

```bash
make init ENV=staging
make plan ENV=staging
make apply ENV=staging
```

State is stored in GCS via the per-env backend HCL files.
