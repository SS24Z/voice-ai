ENV ?= staging
BACKEND=backend/$(ENV)-backend.hcl

init:
	cd envs/$(ENV) && terraform init -backend-config=../$(BACKEND)

plan:
	cd envs/$(ENV) && terraform plan

apply:
	cd envs/$(ENV) && terraform apply -auto-approve

destroy:
	cd envs/$(ENV) && terraform destroy


