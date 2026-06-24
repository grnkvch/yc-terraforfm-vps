SHELL := /bin/bash

.DEFAULT_GOAL := help

export YC_TOKEN ?= $(shell yc iam create-token 2>/dev/null)
export YC_CLOUD_ID ?= $(shell yc config get cloud-id 2>/dev/null)
export YC_FOLDER_ID ?= $(shell yc config get folder-id 2>/dev/null)
export TF_CLI_CONFIG_FILE ?= $(CURDIR)/terraform.rc
SSH_PUBLIC_KEY_FILE ?= $(HOME)/.ssh/id_ed25519.pub
DESTROY_RETRIES ?= 10
DESTROY_RETRY_SECONDS ?= 60
SERVERLESS_CLEANUP_MAX_WAIT_SECONDS ?= 600
SERVERLESS_CLEANUP_POLL_SECONDS ?= 30

ifneq ($(strip $(SSH_PUBLIC_KEY)),)
export TF_VAR_ssh_public_key := $(SSH_PUBLIC_KEY)
else ifneq ($(wildcard $(SSH_PUBLIC_KEY_FILE)),)
export TF_VAR_ssh_public_key ?= $(shell cat "$(SSH_PUBLIC_KEY_FILE)" 2>/dev/null)
endif

.PHONY: help check check-ssh-key init fmt validate plan up output curl destroy clean

help:
	@printf "%s\n" \
		"Targets:" \
		"  make up       init + apply, then print gateway URL" \
		"  make up SSH_PUBLIC_KEY='ssh-ed25519 ...'  pass SSH key inline" \
		"  make up SSH_PUBLIC_KEY_FILE=$$HOME/.ssh/id_rsa.pub  pass SSH key file" \
		"  make curl     call /healthz through API Gateway" \
		"  make destroy  destroy all managed resources" \
		"  make plan     show Terraform plan" \
		"  make fmt      format Terraform files"

check:
	@command -v terraform >/dev/null || { echo "terraform is required"; exit 1; }
	@command -v yc >/dev/null || { echo "yc CLI is required"; exit 1; }
	@test -n "$$YC_TOKEN" || { echo "YC_TOKEN is empty; run yc init/login first"; exit 1; }
	@test -n "$$YC_CLOUD_ID" || { echo "YC_CLOUD_ID is empty; configure yc cloud-id"; exit 1; }
	@test -n "$$YC_FOLDER_ID" || { echo "YC_FOLDER_ID is empty; configure yc folder-id"; exit 1; }

check-ssh-key:
	@if [ -z "$$TF_VAR_ssh_public_key" ] && [ ! -f terraform.tfvars ] && ! compgen -G "*.auto.tfvars" >/dev/null; then \
		echo "SSH public key is required. Create ~/.ssh/id_ed25519.pub, pass SSH_PUBLIC_KEY='ssh-ed25519 ...', or set ssh_public_key in terraform.tfvars"; \
		exit 1; \
	fi

init: check
	terraform init

fmt:
	terraform fmt -recursive

validate: init
	terraform validate

plan: check-ssh-key init fmt
	terraform plan

up: check-ssh-key init fmt
	terraform apply -auto-approve
	@$(MAKE) output

output:
	@terraform output

curl:
	@curl -fsS "$$(terraform output -raw gateway_url)/healthz"
	@printf "\n"

destroy: init
	@if terraform state list 2>/dev/null | grep -q '^yandex_api_gateway\.this$$'; then \
		echo "Destroying API Gateway first so Yandex Cloud can release VPC service networking..."; \
		terraform destroy -target=yandex_api_gateway.this -auto-approve; \
		echo "Waiting 120 seconds for VPC service networking cleanup..."; \
		sleep 120; \
	fi
	@network_id="$$(terraform state show -no-color yandex_vpc_network.this 2>/dev/null | awk '$$1 == "id" && $$2 == "=" { gsub(/"/, "", $$3); print $$3; exit }')"; \
	if [ -n "$$network_id" ] && yc serverless network get-used "$$network_id" >/dev/null 2>&1; then \
		echo "Triggering obsolete serverless network cleanup for $$network_id..."; \
		yc serverless network trigger-used-cleanup "$$network_id" >/dev/null || true; \
		echo "Waiting up to $(SERVERLESS_CLEANUP_MAX_WAIT_SECONDS) seconds for serverless network cleanup..."; \
		waited=0; \
		while yc serverless network get-used "$$network_id" >/dev/null 2>&1 && [ "$$waited" -lt "$(SERVERLESS_CLEANUP_MAX_WAIT_SECONDS)" ]; do \
			sleep "$(SERVERLESS_CLEANUP_POLL_SECONDS)"; \
			waited=$$((waited + $(SERVERLESS_CLEANUP_POLL_SECONDS))); \
		done; \
	fi
	@attempt=1; \
	while [ "$$attempt" -le "$(DESTROY_RETRIES)" ]; do \
		if terraform destroy -auto-approve; then \
			exit 0; \
		fi; \
		if [ "$$attempt" = "$(DESTROY_RETRIES)" ]; then \
			exit 1; \
		fi; \
		echo "Destroy failed; waiting $(DESTROY_RETRY_SECONDS) seconds before retry $$((attempt + 1))/$(DESTROY_RETRIES)..."; \
		sleep "$(DESTROY_RETRY_SECONDS)"; \
		attempt=$$((attempt + 1)); \
	done

clean:
	rm -rf .terraform
