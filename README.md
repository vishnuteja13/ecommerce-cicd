# E-Commerce Platform — CI/CD with Jenkins, Docker, Kubernetes, Prometheus & Grafana

> Production-grade microservices e-commerce platform with a full 3-tier CI/CD pipeline.
> Designed for a 3+ year DevOps engineer portfolio.

---

## Architecture Overview

```
┌─────────────────────────────────────────────────────────────────┐
│  TIER 1 — CI  (Jenkins + Docker + SonarQube + Trivy)           │
│  git push → webhook → lint → test → sonar → build → push ECR   │
└──────────────────────────┬──────────────────────────────────────┘
                           │
┌──────────────────────────▼──────────────────────────────────────┐
│  TIER 2 — CD  (Helm + Kubernetes + k3s)                         │
│  Dev (auto) → Staging (auto) → Smoke tests → Prod (approved)   │
└──────────────────────────┬──────────────────────────────────────┘
                           │
┌──────────────────────────▼──────────────────────────────────────┐
│  TIER 3 — MONITOR  (Prometheus + Grafana + Alertmanager)        │
│  Metrics → Dashboards → Alerts → Slack / Email                  │
└─────────────────────────────────────────────────────────────────┘
```

## Microservices

| Service          | Port | Tech               | Responsibility              |
|------------------|------|--------------------|-----------------------------|
| user-service     | 5001 | Flask + PostgreSQL | Auth, JWT, user profiles    |
| product-service  | 5002 | Flask + Redis      | Catalogue, stock, caching   |
| order-service    | 5003 | Flask + PostgreSQL | Order lifecycle             |
| payment-service  | 5004 | Flask + PostgreSQL | Payment processing          |
| cart-service     | 5005 | Flask + Redis      | Session cart (TTL 24h)      |
| nginx            | 80   | Nginx              | API gateway, rate limiting  |

## Infrastructure Stack

| Tool           | Purpose                                     |
|----------------|---------------------------------------------|
| Terraform      | EC2 m7i.xlarge, VPC, ECR, S3, IAM, EIP      |
| Jenkins        | CI/CD orchestration (Declarative Pipeline)  |
| Docker Compose | Local dev + CI build environment            |
| k3s            | Lightweight Kubernetes on EC2               |
| Helm           | Kubernetes package management               |
| SonarQube      | Static code analysis + quality gates        |
| Trivy          | Container image vulnerability scanning      |
| Prometheus     | Metrics collection + alerting               |
| Grafana        | Dashboards + visualisation                  |
| Alertmanager   | Alert routing (Slack + Email)               |

---

## Quick Start

### 1. Provision Infrastructure

```bash
cd infrastructure/terraform
cp terraform.tfvars.example terraform.tfvars
# edit terraform.tfvars with your values

terraform init
terraform plan
terraform apply
# Note the outputs: jenkins_url, grafana_url, ecr_repositories
```

### 2. Start the stack locally (dev)

```bash
cp .env.example .env
# edit .env

docker-compose up -d
```

Services available at:
- API Gateway:  http://localhost
- Jenkins:      http://localhost:8080
- Grafana:      http://localhost:3000  (admin / admin123)
- Prometheus:   http://localhost:9090

### 3. Configure Jenkins

1. Open Jenkins at `http://<EC2_IP>:8080`
2. Install plugins: `Git`, `Pipeline`, `Docker Pipeline`, `Kubernetes CLI`,
   `SonarQube Scanner`, `Slack Notification`, `Blue Ocean`
3. Add credentials (Manage Jenkins → Credentials):
   - `dockerhub-creds` — Docker Hub username/password
   - `sonarqube-token` — SonarQube token
   - `kubeconfig` — contents of `/home/ubuntu/.kube/config`
   - `jwt-secret-key` — secret string
   - `slack-webhook-url` — Slack incoming webhook URL
4. Create a **Multibranch Pipeline** pointing to this repo
5. Add GitHub webhook: `http://<JENKINS_IP>:8080/github-webhook/`

### 4. Deploy to Kubernetes

```bash
# Namespaces are created by the pipeline, or manually:
kubectl apply -f infrastructure/kubernetes/base/namespaces-ingress.yaml

# Create secrets (production)
kubectl create secret generic ecommerce-secrets \
  --from-literal=database-url="postgresql://..." \
  --from-literal=jwt-secret="your-secret" \
  --namespace ecommerce-prod

# Deploy via Helm (pipeline does this automatically)
helm upgrade --install ecommerce-prod ./infrastructure/kubernetes/helm/ecommerce \
  --namespace ecommerce-prod \
  --set image.tag=latest \
  --values infrastructure/kubernetes/helm/ecommerce/values-prod.yaml
```

---

## Pipeline Flow

```
git push (any branch)
    │
    ▼
Jenkins webhook trigger
    │
    ├── Lint (parallel — all 5 services)
    ├── Unit Tests (parallel — all services)
    ├── SonarQube Analysis
    ├── Quality Gate (blocks on failure)
    ├── Security Scan (Bandit + Safety)
    ├── Docker Build (parallel — all images)
    ├── Trivy Container Scan
    └── Push to ECR/Docker Hub
           │
           ├── (feature/* or develop) → Deploy Dev
           │
           └── (main) → Deploy Staging
                           │
                           ├── Smoke Tests
                           ├── Manual Approval (input())
                           └── Deploy Production (--atomic, rollback on fail)
```

---

## Monitoring Dashboards

| Dashboard            | Panels                                           |
|----------------------|--------------------------------------------------|
| Platform Overview    | RPS, error rate, P95 latency, services up        |
| Service Detail       | Per-service request rate, latency, errors        |
| Infrastructure       | CPU, memory, disk, network per container         |
| Database             | PG connections, query time, Redis memory         |
| Kubernetes           | Pod status, HPA, replica counts                  |
| Jenkins CI           | Build duration, success rate, queue depth        |

---

## Alert Rules

| Alert                   | Threshold           | Severity  |
|-------------------------|---------------------|-----------|
| ServiceDown             | up == 0 for 1m      | critical  |
| HighErrorRate           | 5xx > 5% for 2m     | critical  |
| SlowResponseTime        | P95 > 2s for 5m     | warning   |
| HighCPU                 | CPU > 80% for 5m    | warning   |
| CriticalCPU             | CPU > 95% for 2m    | critical  |
| HighMemory              | Mem > 85% for 5m    | warning   |
| DiskSpaceLow            | Disk < 15% free     | warning   |
| PostgresDown            | pg_up == 0 for 1m   | critical  |
| RedisDown               | redis_up == 0       | critical  |
| PodCrashLooping         | restarts > 5        | critical  |

---

## Resume Bullet Points

> - Built a **production-grade 3-tier CI/CD pipeline** for a Python microservices e-commerce platform using Jenkins declarative pipelines with parallel stages, quality gates, and a manual approval gate for production — reducing deployment time from hours to under 15 minutes
>
> - Containerized 5 Flask microservices (user, product, order, payment, cart) using Docker and Docker Compose with environment-specific configs; deployed to **Kubernetes (k3s)** with HorizontalPodAutoscaler scaling from 2 to 10 replicas based on CPU/memory
>
> - Provisioned a full AWS environment using **Terraform** — EC2 m7i.xlarge, VPC, public/private subnets, ECR repositories, S3, IAM roles, CloudWatch alarms, and EIP — enabling one-command infrastructure creation
>
> - Integrated **SonarQube quality gates and Trivy container scanning** into the Jenkins pipeline, blocking deployments on code coverage drops or HIGH/CRITICAL CVEs
>
> - Built a **Prometheus + Grafana observability stack** with 5 custom dashboards, 15+ alert rules routed to Slack and email via Alertmanager — tracking P95 latency, error rate, container CPU/memory, PostgreSQL connections, and Redis memory across all environments

---

## Project Structure

```
ecommerce-cicd/
├── app/
│   ├── user/          # User auth service (Flask + PostgreSQL + JWT)
│   ├── api/           # Product catalogue (Flask + Redis cache)
│   ├── order/         # Order management (Flask + PostgreSQL)
│   ├── payment/       # Payment processing (Flask + PostgreSQL)
│   └── cart/          # Shopping cart (Flask + Redis TTL)
├── infrastructure/
│   ├── terraform/     # EC2, VPC, ECR, S3, IAM
│   └── kubernetes/    # Deployments, Services, HPA, Ingress, PDB
├── monitoring/
│   ├── prometheus/    # prometheus.yml + alert_rules.yml + alertmanager.yml
│   └── grafana/       # Dashboards JSON + provisioning
├── nginx/             # API gateway config
├── scripts/           # DB init SQL
├── tests/smoke/       # Post-deploy smoke tests
├── Jenkinsfile        # Declarative 3-tier pipeline
├── docker-compose.yml # Full stack (dev + monitoring)
└── .env.example       # Environment template
```
