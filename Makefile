# Git
GIT_REVISION ?= $(shell git rev-parse --short HEAD)
GIT_TAG ?= $(shell git describe --tags --abbrev=0 | sed -e s/v//g)

# Azure
APPLICATION_ID ?= $(shell az ad sp list --display-name $(APPLICATION_NAME) --query "[0].appId" --output tsv)
APPLICATION_NAME ?= "template-bicep_dev"
SUBSCRIPTION_ID ?= $(shell az account show --query id --output tsv)
SUBSCRIPTION_NAME ?= $(shell az account show --query name --output tsv)
TENANT_ID ?= $(shell az account show --query tenantId --output tsv)

# Bicep
# Single source of the Bicep version: main.json embeds it, so every environment must use the same one.
BICEP_VERSION ?= v0.43.8
# Prefer the binary from 'make install-bicep': hosted runners ship another version in PATH.
BICEP ?= $(firstword $(wildcard $(HOME)/.azure/bin/bicep) bicep)
PYTHON ?= python3
export BICEP
SCENARIO ?= hello_world
SCENARIO_DIR ?= infra/scenarios/$(SCENARIO)
SCENARIO_DIR_LIST ?= $(shell find infra/scenarios -maxdepth 1 -mindepth 1 -type d -print)
LOCATION ?= japaneast
DEPLOYMENT_NAME ?= $(SCENARIO)_deployment
# Number of parallel processes used by xargs (defaults to CPU core count; override with PARALLEL=1 to run sequentially)
PARALLEL ?= $(shell getconf _NPROCESSORS_ONLN 2>/dev/null || nproc 2>/dev/null || echo 4)

.PHONY: help
help:
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-30s\033[0m %s\n", $$1, $$2}'
.DEFAULT_GOAL := help

.PHONY: info
info: ## show information
	@echo "SUBSCRIPTION_ID: $(SUBSCRIPTION_ID)"
	@echo "SUBSCRIPTION_NAME: $(SUBSCRIPTION_NAME)"
	@echo "TENANT_ID: $(TENANT_ID)"
	@echo "GIT_REVISION: $(GIT_REVISION)"
	@echo "GIT_TAG: $(GIT_TAG)"

.PHONY: install-deps-dev
install-deps-dev: ## install dependencies for development
	@which az > /dev/null || echo "Please install Azure CLI: https://docs.microsoft.com/cli/azure/install-azure-cli"
	@which gh > /dev/null || echo "Please install GitHub CLI: https://cli.github.com/"
	@which trivy > /dev/null || echo "Please install Trivy: https://aquasecurity.github.io/trivy/v0.57/getting-started/installation/"

.PHONY: install-bicep
install-bicep: ## install the pinned Bicep CLI
	az bicep install --version $(BICEP_VERSION)

.PHONY: _bicep-version
_bicep-version:
	@$(BICEP) --version | grep -qF "version $(BICEP_VERSION:v%=%) " || { \
		echo "Error: Bicep $(BICEP_VERSION) is required, but $(BICEP) is another version or missing. Run 'make install-bicep'." ; \
		exit 1 ; \
	}

.PHONY: new-scenario
new-scenario: _bicep-version ## create a scenario skeleton (SCENARIO=<snake_case> DESCRIPTION="<one sentence>")
	@$(PYTHON) scripts/scenario.py new "$(SCENARIO)" --description "$(DESCRIPTION)"
	@$(MAKE) --no-print-directory docs

.PHONY: lint
lint: _bicep-version ## lint all bicep files
	$(BICEP) lint --pattern 'infra/**/*.bicep'

.PHONY: trivy
trivy: ## run trivy security scan
	trivy config infra

.PHONY: fix
fix: _bicep-version ## fix formatting of all bicep and bicepparam files
	$(BICEP) format --pattern 'infra/**/*.bicep'
	$(BICEP) format --pattern 'infra/**/*.bicepparam'

.PHONY: build
build: _bicep-version ## build main.json of all scenarios
	$(BICEP) build --pattern 'infra/scenarios/*/main.bicep'

.PHONY: docs
docs: build ## build main.json and regenerate README blocks
	$(PYTHON) scripts/scenario.py docs

.PHONY: check
check: _bicep-version ## run every static check (no Azure login required)
	$(PYTHON) -m unittest discover --start-directory scripts
	$(PYTHON) scripts/scenario.py check

.PHONY: test
test: ## what-if deployment of SCENARIO (requires Azure login)
	az deployment sub what-if \
		--name $(DEPLOYMENT_NAME) \
		--location $(LOCATION) \
		--template-file $(SCENARIO_DIR)/main.bicep \
		--parameters $(SCENARIO_DIR)/main.bicepparam

.PHONY: ci-test
ci-test: check trivy ## run static checks and what-if of all scenarios (override with PARALLEL=1 for sequential)
	@printf '%s\n' $(notdir $(SCENARIO_DIR_LIST)) \
		| xargs -P $(PARALLEL) -I {} $(MAKE) --no-print-directory test SCENARIO={}

.PHONY: deploy
deploy: ## deploy resources
	az deployment sub create \
		--name $(DEPLOYMENT_NAME) \
		--location $(LOCATION) \
		--template-file $(SCENARIO_DIR)/main.bicep \
		--parameters $(SCENARIO_DIR)/main.bicepparam

.PHONY: output
output: ## show output values
	@az deployment sub show \
		--name $(DEPLOYMENT_NAME) \
		--query properties.outputs
