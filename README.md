# Multi-Cloud App Deployment to GKE, AKS, and EKS

This project demonstrates a production-grade CI/CD pipeline that provisions infrastructure and deploys a containerized application to **AWS EKS**, **Azure AKS**, and **Google GKE** simultaneously.

## 🏗 Architecture

The pipeline follows a GitOps-style infrastructure-as-code workflow:

```mermaid
graph TD
    User((Developer)) -->|Push Code| GH[GitHub Repository]
    GH -->|Trigger| CD[GitHub Actions Pipeline]

    subgraph "Stage 1: Infrastructure Provisioning (Terraform)"
        CD -->|OIDC Auth + Terraform Apply| AWS_Infra[AWS API]
        CD -->|OIDC Auth + Terraform Apply| Azure_Infra[Azure ARM]
        CD -->|OIDC Auth + Terraform Apply| GCP_Infra[GCP API]

        AWS_Infra -->|Create/Update| EKS[Amazon EKS Cluster]
        Azure_Infra -->|Create/Update| AKS[Azure AKS Cluster]
        GCP_Infra -->|Create/Update| GKE[Google GKE Cluster]
    end

    subgraph "Stage 2: Build & Publish"
        CD -->|Docker Build| Image[Container Image]
        Image -->|Push| Registry[Docker Registry / GHCR]
    end

    subgraph "Stage 3: Application Deployment"
        Registry -->|Pull Image| EKS
        Registry -->|Pull Image| AKS
        Registry -->|Pull Image| GKE
        CD -->|Kubectl Apply| EKS
        CD -->|Kubectl Apply| AKS
        CD -->|Kubectl Apply| GKE
    end
```

### Key Components

1.  **Source Control**: GitHub (Monorepo for App + Infra).
2.  **CI/CD**: GitHub Actions.
3.  **Authentication**: Keyless **OIDC Integration** with AWS IAM, Azure AD, and GCP Workload Identity.
4.  **Infrastructure as Code**: Terraform modules for each cloud provider.
5.  **Container Registry**: Docker Hub (or GHCR/ECR/ACR/GCR).
6.  **Orchestration**: Kubernetes (EKS, AKS, GKE).

## 🚀 Deployment Guide

Follow the step-by-step instructions in the [DEPLOYMENT_GUIDE.md](DEPLOYMENT_GUIDE.md) to set up:
1.  Cloud Provider Permissions (IAM).
2.  OIDC Trust Relationships.
3.  Terraform Remote State Buckets.
4.  GitHub Secrets.

## 📂 Project Structure

```
├── .github/workflows
│   └── deploy.yaml      # The main CI/CD pipeline
├── infra
│   ├── aws              # Terraform for EKS & VPC
│   ├── azure            # Terraform for AKS & RG
│   └── gcp              # Terraform for GKE
├── k8s
│   └── app.yaml         # Kubernetes Deployment & Service Manifests
└── Dockerfile           # Application container definition
```
