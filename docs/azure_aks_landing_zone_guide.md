# Azure AKS Landing Zone & Microservices Deployment Guide

This document defines the production architecture, network topology, infrastructure-as-code (IaC), GitOps pipelines, observability, and disaster recovery strategies for deploying the visual workspace (**Sleekly**) microservices onto Microsoft Azure using Azure Kubernetes Service (AKS).

---

## 🏛️ 1. Architecture & Networking Overview

The deployment pattern leverages an enterprise **Hub-and-Spoke** network topology. All internet-facing ingress is routed through an Azure Application Gateway with Web Application Firewall (WAF), which proxies traffic down to a private AKS cluster.

```mermaid
flowchart TD
    Internet([Public Internet]) -->|HTTPS:443| AppGW[Azure Application Gateway + WAF v2]
    
    subgraph HubVNet["Hub VNet (sleekly-hub-vnet)"]
        AppGW
        Bastion[Azure Bastion]
    end
    
    subgraph SpokeVNet["Spoke VNet (sleekly-spoke-vnet)"]
        subgraph AKSCluster["AKS Private Cluster (System & User Node Pools)"]
            Ingress[Nginx Ingress Controller]
            AuthService[sleekly-auth-service Pods]
            CanvasService[sleekly-canvas-service Pods]
            JournalService[sleekly-journal-service Pods]
            Frontend[sleekly-frontend Pods]
        end
        
        subgraph PrivateEndpoints["Database Private Subnet"]
            DB_PE[PostgreSQL Private Endpoint]
        end
    end
    
    HubVNet <==>|VNet Peering| SpokeVNet
    AppGW -->|Private IP Routing| Ingress
    Ingress -->|ClusterIP Service| Frontend
    Ingress -->|ClusterIP /api/auth/| AuthService
    Ingress -->|ClusterIP /api/canvas/| CanvasService
    Ingress -->|ClusterIP /api/journal/| JournalService
    
    CanvasService & JournalService & AuthService -->|SSL Encrypted Link| DB_PE
    DB_PE --> DB[(Azure Database for PostgreSQL Flexible Server)]
```

### 1.1 Network Segmentation (Subnet Strategy)
* **Hub Virtual Network (`sleekly-hub-vnet`)**:
  * `AppGatewaySubnet` (`/24`): Exposes public port 443. Housing Application Gateway WAF.
  * `AzureBastionSubnet` (`/26`): Secure bastion hosting for operational SSH.
* **Spoke Virtual Network (`sleekly-spoke-vnet`)**:
  * `AksNodesSubnet` (`/22`): Hosts AKS nodes. Configured with Azure CNI Overlay.
  * `PrivateEndpointsSubnet` (`/27`): Hosts Private Endpoints for PostgreSQL and Key Vault.

### 1.2 Ingress Routing Rules
The Application Gateway routes incoming traffic to the private Load Balancer IP of the **Nginx Ingress Controller** inside AKS:
* Path `/*` -> routes to `sleekly-frontend-service` on port `3000`.
* Path `/api/auth/*` -> routes to `sleekly-auth-service` on port `8081`.
* Paths `/api/workspace/*`, `/api/cards/*`, `/api/whiteboard/*`, `/api/media/*` -> routes to `sleekly-canvas-service` on port `8082`.
* Path `/api/journal/*` -> routes to `sleekly-journal-service` on port `8083`.

---

## 🛠️ 2. Infrastructure as Code (Terraform)

All infrastructure is provisioned via modularized Terraform. The configuration is divided into four modules: `networking`, `security`, `database`, and `aks`.

### 2.1 remote_state Configuration
State files are encrypted and locked using an Azure Storage Account container with blob lease locking.
```hcl
terraform {
  backend "azurerm" {
    resource_group_name  = "sleekly-terraform-rg"
    storage_account_name = "sleeklytfstate"
    container_name       = "tfstate"
    key                  = "prod.terraform.tfstate"
  }
}
```

### 2.2 AKS Configuration (Private Cluster)
```hcl
resource "azurerm_kubernetes_cluster" "aks" {
  name                    = "sleekly-prod-aks"
  location                = var.location
  resource_group_name     = var.rg_name
  dns_prefix              = "sleekly-prod"
  private_cluster_enabled = true
  
  network_profile {
    network_plugin      = "azure"
    network_data_plane  = "cilium" # Enable high-performance eBPF network policies
    network_policy      = "cilium"
    outbound_type       = "userDefinedRouting" # Node egress through Azure Firewall
  }

  default_node_pool {
    name       = "systempool"
    node_count = 3
    vm_size    = "Standard_D4s_v5"
    os_disk_size_gb = 128
    vnet_subnet_id  = var.aks_subnet_id
  }

  identity {
    type = "SystemAssigned"
  }
}
```

---

## 🔐 3. Security & Secrets Management

To adhere to the principle of zero hardcoded secrets, the microservices fetch database passwords and JWT secrets dynamically from **Azure Key Vault** using **Workload Identity** and the **Secrets Store CSI Driver**.

```mermaid
sequenceDiagram
    participant Pod as Microservice Pod
    participant CSI as Secrets Store CSI Driver
    participant AWI as Azure Workload Identity (OIDC)
    participant AKV as Azure Key Vault
    
    Pod->>CSI: Mount Volume Request
    CSI->>AWI: Request Token for ServiceAccount
    AWI-->>CSI: Return federated token
    CSI->>AKV: Fetch Secret using Federated Token
    AKV-->>CSI: Return plain text secrets
    CSI->>Pod: Mount secrets as filesystem files (e.g. /mnt/secrets/DATABASE_URL)
```

### 3.1 Service Account Manifest Example
```yaml
apiVersion: v1
kind: ServiceAccount
metadata:
  name: sleekly-auth-sa
  namespace: sleekly-prod
  annotations:
    azure.workload.identity/client-id: "YOUR_MANAGED_IDENTITY_CLIENT_ID"
```

### 3.2 SecretProviderClass Manifest
```yaml
apiVersion: secrets-store.csi.x-k8s.io/v1
kind: SecretProviderClass
metadata:
  name: sleekly-keyvault-secrets
  namespace: sleekly-prod
spec:
  provider: azure
  parameters:
    usePodIdentity: "false"
    useVMManagedIdentity: "false"
    clientID: "YOUR_MANAGED_IDENTITY_CLIENT_ID"
    keyvaultName: "sleekly-prod-kv"
    objects: |
      array:
        - |
          objectName: database-url
          objectType: secret
        - |
          objectName: jwt-secret
          objectType: secret
    tenantId: "YOUR_AZURE_TENANT_ID"
```

---

## 💾 4. Managed Database Tier

We use **Azure Database for PostgreSQL (Flexible Server)** configured with Zone-Redundant High Availability and Private Link.

### 4.1 PostgreSQL Spec
* **Compute**: General Purpose, 4 vCPUs (`Standard_D4ds_v5`).
* **High Availability**: Zone-redundant enabled (Primary in Zone 1, Secondary in Zone 2).
* **Networking**: Private Access (VNet Integration) to prevent public internet access.
* **SSL Enforcement**: Mandatory TLS 1.3 encryption.

### 4.2 Application Migration Runner
Migrations are executed as a **Kubernetes Job** during the CD deployment phase. The Job utilizes `sqlx-cli` inside the database helper image to ensure schema version matching prior to rolling updates:
```yaml
apiVersion: batch/v1
kind: Job
metadata:
  name: sleekly-db-migration-job
  namespace: sleekly-prod
spec:
  template:
    spec:
      serviceAccountName: sleekly-auth-sa
      containers:
      - name: migration-runner
        image: mcr.microsoft.com/cbl-mariner/base/core:2.0
        command: ["/bin/sh", "-c"]
        args:
          - "curl -L https://github.com/launchbadge/sqlx/releases/download/v0.7.4/sqlx-cli-linux-amd64 -o sqlx && chmod +x sqlx && ./sqlx migrate run --database-url $DATABASE_URL"
        env:
        - name: DATABASE_URL
          valueFrom:
            secretKeyRef:
              name: sleekly-db-secret
              key: database-url
      restartPolicy: OnFailure
```

---

## 🚀 5. GitOps & CI/CD Pipelines

Pipelines are divided into two concerns: **CI (Continuous Integration)** running via GitHub Actions or Azure DevOps, and **CD (Continuous Delivery)** running via ArgoCD.

### 5.1 CI Pipelines (GitHub Actions & Azure DevOps)

#### 5.1.1 CI Pipeline: GitHub Actions
Each microservice repository runs a workflow on commit to build, tag, scan, and push Docker images to the Azure Container Registry (ACR).

```yaml
name: CI Pipeline

on:
  push:
    branches: [ main ]

jobs:
  build-and-push:
    runs-on: ubuntu-latest
    steps:
    - uses: actions/checkout@v4

    - name: Azure Login
      uses: azure/login@v2
      with:
        creds: ${{ secrets.AZURE_CREDENTIALS }}

    - name: ACR Login
      run: az acr login --name sleeklyprodacr

    - name: Build & Tag Image
      run: |
        docker build -t sleeklyprodacr.azurecr.io/sleekly-auth-service:${{ github.sha }} .
        docker tag sleeklyprodacr.azurecr.io/sleekly-auth-service:${{ github.sha }} sleeklyprodacr.azurecr.io/sleekly-auth-service:latest

    - name: Scan Image (Trivy)
      uses: aquasecurity/trivy-action@master
      with:
        image-ref: 'sleeklyprodacr.azurecr.io/sleekly-auth-service:${{ github.sha }}'
        format: 'table'
        exit-code: '1' # Fails the pipeline if Critical vulnerabilities are found
        ignore-unfixed: true
        severity: 'CRITICAL,HIGH'

    - name: Push Image
      run: |
        docker push sleeklyprodacr.azurecr.io/sleekly-auth-service:${{ github.sha }}
        docker push sleeklyprodacr.azurecr.io/sleekly-auth-service:latest
```

#### 5.1.2 CI Pipeline: Azure DevOps Pipelines
If your organization standardizes on Azure DevOps, the following multi-stage YAML pipeline builds, tags, scans, and pushes the container image to Azure Container Registry (ACR):

```yaml
trigger:
  branches:
    include:
      - main

variables:
  # ACR connection config
  dockerRegistryServiceConnection: 'sleekly-acr-connection'
  imageRepository: 'sleekly-auth-service'
  containerRegistry: 'sleeklyprodacr.azurecr.io'
  dockerfilePath: '$(Build.SourcesDirectory)/Dockerfile'
  tag: '$(Build.BuildId)'
  vmImageName: 'ubuntu-latest'

stages:
- stage: BuildAndScan
  displayName: Build, Scan & Push
  jobs:
  - job: BuildJob
    displayName: Container Build
    pool:
      vmImage: $(vmImageName)
    steps:
    - task: Docker@2
      displayName: Build Docker Image
      inputs:
        command: build
        repository: $(imageRepository)
        dockerfile: $(dockerfilePath)
        containerRegistry: $(dockerRegistryServiceConnection)
        tags: |
          $(tag)
          latest

    # Vulnerability analysis using Trivy
    - script: |
        sudo apt-get install -y wget apt-transport-https gnupg lsb-release
        wget -qO - https://aquasecurity.github.io/trivy-repo/deb/public.key | sudo apt-key add -
        echo "deb https://aquasecurity.github.io/trivy-repo/deb $(lsb_release -sc) main" | sudo tee -a /etc/apt/sources.list.d/trivy.list
        sudo apt-get update && sudo apt-get install -y trivy
        trivy image --exit-code 1 --severity CRITICAL,HIGH --ignore-unfixed $(containerRegistry)/$(imageRepository):$(tag)
      displayName: 'Vulnerability Scanning via Trivy'

    - task: Docker@2
      displayName: Push Docker Image to ACR
      inputs:
        command: push
        repository: $(imageRepository)
        containerRegistry: $(dockerRegistryServiceConnection)
        tags: |
          $(tag)
          latest
```

### 5.2 CD Pipeline: GitOps via ArgoCD
ArgoCD runs inside AKS and syncs the desired manifests repository with the cluster state.

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: sleekly-microservices-app
  namespace: argocd
spec:
  project: default
  source:
    repoURL: 'https://github.com/your-org/sleekly-manifests.git'
    targetRevision: HEAD
    path: environments/production
  destination:
    server: 'https://kubernetes.default.svc'
    namespace: sleekly-prod
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
```

---

## 📊 6. Observability & Golden Signals Monitoring

Observability relies on **OpenTelemetry (OTel)** for trace and metric ingestion, backed by **Prometheus** for storage and **Grafana** for visualizations.

```mermaid
flowchart LR
    Pods[Microservices Pods] -->|OTLP Traces & Metrics| OTel[OpenTelemetry Collector]
    OTel -->|Write Metrics| Prom[Prometheus TSDB]
    OTel -->|Write Traces| Jaeger[Jaeger/Azure Monitor]
    Prom --> Grafana[Grafana Dashboards]
```

### 6.1 SRE Golden Signals Dashboard Strategy
* **Latency**: Measure HTTP request duration inside Axum routes via OTel middleware. Set alerts if the 95th percentile exceeds `500ms`.
* **Traffic**: Record requests per second (RPS) metrics.
* **Errors**: Alert on HTTP `5xx` rate exceeding `1%` of total traffic over a 5-minute rolling window.
* **Saturation**: Track node CPU/Memory usage and connection pool availability via `prometheus-node-exporter` and SQLx metrics.

### 6.2 Prometheus AlertRule (Latency)
```yaml
apiVersion: monitoring.coreos.com/v1
kind: PrometheusRule
metadata:
  name: sleekly-latency-alerts
  namespace: sleekly-prod
spec:
  groups:
  - name: latency.rules
    rules:
    - alert: HighResponseLatency
      expr: histogram_quantile(0.95, sum(rate(http_request_duration_seconds_bucket[5m])) by (le)) > 0.5
      for: 5m
      labels:
        severity: critical
      annotations:
        summary: "95th percentile latency of {{ $labels.instance }} is above 500ms"
```

---

## 🌪️ 7. Disaster Recovery (DR) & Backup

To guarantee a Recovery Time Objective (**RTO**) of `< 1 hour` and a Recovery Point Objective (**RPO**) of `< 5 minutes`:

### 7.1 Active-Passive Multi-Region Topology
* **Primary Region**: `eastus2` (Active)
* **Secondary Region**: `centralus` (Standby / Passive)

### 7.2 Database Geo-Replication
* Provision Azure PostgreSQL Flexible Server with **Geo-Redundant backup** enabled.
* Set up a **read replica** in the standby region (`centralus`). During failover, run the promotion command:
  ```bash
  az postgres flexible-server replica stop-replication --resource-group sleekly-dr-rg --name sleekly-prod-db-standby
  ```

### 7.3 Cluster Replication via GitOps
Because the entire application state is stored in Git, spinning up the secondary AKS cluster takes minutes:
1. Apply the same Terraform configuration targeting the standby region variables.
2. Bootstrap ArgoCD in the new standby cluster pointing to the production manifests branch.
3. Update Azure Traffic Manager / Front Door routing weights to target the new Application Gateway endpoint in `centralus`.
