# Sleekly Microservices Infrastructure & Orchestration (`sleekly-infra`)

This repository contains all infrastructure as code, deployments, monitoring configuration, CI/CD pipelines, and local orchestration configuration for the visual workspace (**Sleekly**) microservices.

---

## 📂 Directory Layout

```text
sleekly-infra/
├── docker-compose.yml           # Local dev orchestrator (builds services & proxy)
├── nginx.conf                   # Local API gateway / Ingress reverse proxy configuration
│
├── docs/                        # Architecture and operations documentation
│   ├── azure_aks_landing_zone_guide.md
│   └── local_docker_testing_guide.md
│
├── helm/                        # Helm charts for deploying to Azure AKS
│   ├── sleekly-auth/            # Auth microservice chart (Workload Identity, Secrets CSI)
│   ├── sleekly-canvas/          # Canvas microservice chart (PVC mounts for media files)
│   ├── sleekly-journal/         # Journal microservice chart
│   └── sleekly-gateway/         # Nginx Ingress routing controller rules
│
├── terraform/                   # Infrastructure as Code (IaC) for Azure landing zone
│   ├── main.tf                  # Root modules orchestration & remote backend
│   ├── variables.tf             # Custom environment variables
│   ├── outputs.tf               # DNS names and resource identifiers
│   └── modules/
│       ├── networking/          # Hub-and-Spoke VNet peering & subnets
│       ├── security/            # Key Vault & federated credential setup
│       ├── database/            # Zone-redundant Azure PostgreSQL Flexible Server
│       └── aks/                 # Private AKS Cluster with Cilium network policies
│
├── pipelines/                   # Azure DevOps Pipeline YAML files
│   ├── ci-auth.yml              # CI pipeline for building & scanning auth service
│   ├── ci-canvas.yml            # CI pipeline for building & scanning canvas service
│   ├── ci-journal.yml           # CI pipeline for building & scanning journal service
│   └── cd-deploy.yml            # CD pipeline executing Helm deployment tasks to AKS
│
└── monitoring/                  # Observability & alerting configs
    ├── prometheus-rules.yaml    # AlertRules for 4 SRE Golden Signals
    └── grafana-dashboard.json   # SRE Golden Signals Grafana dashboard layout
```

---

## 🚀 Local Development Quickstart

To run the entire microservices stack (Auth service, Canvas service, Journal service, Frontend, and Gateway proxy) locally:

1. Clone all service repositories and this infrastructure repository into the same parent folder:
   ```text
   workspace/
   ├── sleekly-auth-service/
   ├── sleekly-canvas-service/
   ├── sleekly-journal-service/
   └── sleekly-infra/
   ```
2. Navigate to the `sleekly-infra/` directory:
   ```bash
   cd sleekly-infra
   ```
3. Boot up the services:
   ```bash
   docker compose up --build
   ```
4. Access the application:
   * **Frontend App**: `http://localhost:3000`
   * **Nginx API Gateway**: `http://localhost:8080`

For deep-dive testing flows, see the [Local Docker Testing Guide](docs/local_docker_testing_guide.md).

---

## 🏛️ Production Cloud Deployment

Production deployment targets a secure **Azure AKS Landing Zone**. All provisioning, secrets management, GitOps synchronization, and observability setup are described in the [Azure AKS Landing Zone Guide](docs/azure_aks_landing_zone_guide.md).
