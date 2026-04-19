# Local parity with CI. Run `make <target>` before pushing to catch findings
# locally. Each target mirrors a gate in .github/workflows/ci.yml.

SHELL       := bash
APP_DIR     := app
IMAGE_NAME  ?= ghcr.io/abadnaseer/devsecops-pipeline
IMAGE_TAG   ?= local

.PHONY: help install lint test build docker sast sca secrets iac container all clean

help:
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN{FS=":.*?## "}; {printf "  \033[36m%-14s\033[0m %s\n", $$1, $$2}'

install: ## install app deps + pre-commit hooks
	cd $(APP_DIR) && npm ci
	command -v pre-commit >/dev/null && pre-commit install || echo "skip: install pre-commit via pip"

lint: ## lint app code
	cd $(APP_DIR) && npm run lint

test: ## run unit tests
	cd $(APP_DIR) && npm test

build: ## compile TS
	cd $(APP_DIR) && npm run build

docker: ## build container image
	docker build -t $(IMAGE_NAME):$(IMAGE_TAG) $(APP_DIR)

sast: ## Semgrep SAST scan
	docker run --rm -v "$(PWD):/src" returntocorp/semgrep:1.79.0 \
		semgrep --config auto --error --severity WARNING /src

sca: ## dependency vuln scan (Trivy fs)
	docker run --rm -v "$(PWD):/src" aquasec/trivy:0.52.2 \
		fs --severity HIGH,CRITICAL --exit-code 1 /src

secrets: ## Gitleaks scan
	docker run --rm -v "$(PWD):/src" zricethezav/gitleaks:v8.18.4 \
		detect --source /src --no-banner --config /src/.gitleaks.toml

iac: ## Checkov scan over Dockerfile + workflows
	docker run --rm -v "$(PWD):/src" bridgecrew/checkov:3.2.165 \
		-d /src --quiet --compact --framework dockerfile,github_actions

container: docker ## build image + Trivy image scan
	docker run --rm -v /var/run/docker.sock:/var/run/docker.sock \
		aquasec/trivy:0.52.2 image --severity HIGH,CRITICAL --exit-code 1 \
		$(IMAGE_NAME):$(IMAGE_TAG)

all: lint test sast sca secrets iac container ## run every gate CI runs

clean:
	rm -rf $(APP_DIR)/node_modules $(APP_DIR)/dist $(APP_DIR)/coverage
	rm -f *.sarif sbom.* trivy-results.*
