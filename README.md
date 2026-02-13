# Multi-Cloud Kubernetes Deployment Pipeline

This repository contains a production-ready CI/CD pipeline for deploying containerized applications to **AWS EKS**, **Azure AKS**, and **Google GKE** simultaneously using GitHub Actions.

## 🏗 Architecture

The pipeline follows a GitOps-style workflow:
1.  **Code Push**: Developers push code to the `main` branch.
2.  **CI (Continuous Integration)**:
    - GitHub Actions triggers the workflow.
    - Docker image is built and pushed to a container registry (e.g., Docker Hub, GHCR).
3.  **CD (Continuous Deployment)**:
    - The pipeline authenticates with AWS, Azure, and GCP using **OpenID Connect (OIDC)** (Keyless authentication).
    - Deployments run in parallel for speed.
    - Kubernetes manifests are updated with the new image tag.
    - `kubectl rollout status` ensures successful deployment.

> **[🚀 CLICK HERE FOR THE STEP-BY-STEP DEPLOYMENT GUIDE](DEPLOYMENT_GUIDE.md)**
> Start here to configure your cloud providers and GitHub secrets.

## 🏗 Infrastructure as Code (Terraform)

This repository includes Terraform configurations to automatically provision your clusters.
See [infra/README.md](infra/README.md) for details on state management and customization.

## 🔐 Authentication Setup (OIDC)

Secure, passwordless authentication is implemented for all cloud providers.

### 1. AWS (IAM + OIDC)
Create an OIDC provider for GitHub and an IAM Role.

```bash
# maintainer: create OIDC provider
aws iam create-open-id-connect-provider --url "https://token.actions.githubusercontent.com" --client-id-list "sts.amazonaws.com" --thumbprint-list "6938fd4d98bab03faadb97b34396831e3780aea1"

# create trust policy (trust-policy.json)
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Principal": {
                "Federated": "arn:aws:iam::ACCOUNT_ID:oidc-provider/token.actions.githubusercontent.com"
            },
            "Action": "sts:AssumeRoleWithWebIdentity",
            "Condition": {
                "StringLike": {
                    "token.actions.githubusercontent.com:sub": "repo:OWNER/REPO:*"
                }
            }
        }
    ]
}

# Create Role
aws iam create-role --role-name GitHubAction-EKS-Role --assume-role-policy-document file://trust-policy.json
```

### 2. Azure (Workload Identity)
Create a Service Principal and Federated Credential.

```bash
# Create App Registration & SP
az ad sp create-for-rbac --name "github-actions-aks" --role contributor --scopes /subscriptions/SUBSCRIPTION_ID

# Create Federated Credential
az ad app federated-credential create --id APP_ID --parameters credential.json
# content of credential.json:
{
    "name": "github-actions-main",
    "issuer": "https://token.actions.githubusercontent.com",
    "subject": "repo:OWNER/REPO:ref:refs/heads/main",
    "description": "Deploy to AKS from GitHub Actions",
    "audiences": ["api://AzureADTokenExchange"]
}
```

### 3. Google Cloud (Workload Identity Federation)
Create a Workload Identity Pool and Provider.

```bash
# Create Pool
gcloud iam workload-identity-pools create "github-pool" --project="PROJECT_ID" --location="global" --display-name="GitHub Actions Pool"

# Create Provider
gcloud iam workload-identity-pools providers create-oidc "github-provider" \
  --project="PROJECT_ID" --location="global" --workload-identity-pool="github-pool" \
  --display-name="GitHub Actions Provider" \
  --attribute-mapping="google.subject=assertion.sub,attribute.actor=assertion.actor,attribute.repository=assertion.repository" \
  --issuer-uri="https://token.actions.githubusercontent.com"

# Allow Service Account Impersonation
gcloud iam service-accounts add-iam-policy-binding "SERVICE_ACCOUNT@PROJECT_ID.iam.gserviceaccount.com" \
  --project="PROJECT_ID" \
  --role="roles/iam.workloadIdentityUser" \
  --member="principalSet://iam.googleapis.com/projects/PROJECT_NUMBER/locations/global/workloadIdentityPools/github-pool/attribute.repository/OWNER/REPO"
```

## 🔑 Required GitHub Secrets

Configure the following secrets in your GitHub Repository settings:

| Secret Name | Description |
|---|---|
| `DOCKER_USERNAME` | Docker Hub Username |
| `DOCKER_PASSWORD` | Docker Hub Access Token |
| `DOCKER_REGISTRY` | e.g. `docker.io` or `ghcr.io` |
| `DOCKER_REPOSITORY`| e.g. `myuser/myapp` |
| `AWS_ROLE_TO_ASSUME` | The ARN of the AWS IAM Role created above |
| `AWS_REGION` | AWS Region (e.g., `us-east-1`) |
| `EKS_CLUSTER_NAME` | Name of your EKS Cluster |
| `AZURE_CLIENT_ID` | App ID of the Azure App Registration |
| `AZURE_TENANT_ID` | Azure Tenant ID |
| `AZURE_SUBSCRIPTION_ID` | Azure Subscription ID |
| `AZURE_RESOURCE_GROUP` | Resource Group of AKS Cluster |
| `AKS_CLUSTER_NAME` | Name of your AKS Cluster |
| `GCP_WORKLOAD_IDENTITY_PROVIDER` | Full ID of the WIF Provider (projects/...) |
| `GCP_SERVICE_ACCOUNT` | Email of the GCP Service Account |
| `GCP_REGION` | GCP Region (e.g., `us-central1`) |
| `GKE_CLUSTER_NAME` | Name of your GKE Cluster |

## 🚀 Deployment

1.  Make sure your Clusters are running.
2.  Commit changes to the `main` branch.
3.  Monitor the "Actions" tab in GitHub.

## ✅ Best Practices

-   **Environment Separation**: Use separate branches (e.g., `develop`, `staging`, `main`) mapped to different environments/namespaces.
-   **Secrets Management**: Never commit secrets. Use GitHub Secrets or a dedicated secret manager (AWS Secrets Manager, Azure Key Vault, Google Secret Manager) synced via External Secrets Operator.
-   **Rollback Strategy**: The pipeline verifies `rollout status`. If it fails, manual rollback can be triggered via `kubectl rollout undo`.
-   **Monitoring**: Integrate Prometheus/Grafana or cloud-native monitoring (CloudWatch, Azure Monitor, Cloud Operations) to track application health.
