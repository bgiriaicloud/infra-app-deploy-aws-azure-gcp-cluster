# Multi-Cloud Deployment Guide

This guide provides a step-by-step walkthrough to configure secure, keyless authentication (OIDC), provision infrastructure using Terraform, and deploy the application to AWS EKS, Azure AKS, and Google GKE.

---

## 📋 Prerequisites

Ensure you have the following CLI tools installed and authenticated with administrative privileges if running locally:

*   **Git**: `git --version`
*   **Terraform**: `terraform -version`
*   **AWS CLI**: `aws --version`
*   **Azure CLI**: `az --version`
*   **Google Cloud CLI**: `gcloud --version`
*   **Kubectl**: `kubectl version --client`

---

## ☁️ Part 1: Configure Cloud Authentication (OIDC) & Permissions

We will configure "Workload Identity Federation" so GitHub Actions can provision infrastructure and deploy apps without long-lived secrets.

> **⚠️ Important:** Since the pipeline now provisions infrastructure (EKS, AKS, GKE), the Identities created below need high-level permissions (e.g., AdministratorAccess, Contributor, Owner) to create resources.

### 1. AWS Configuration (IAM + OIDC)

**Goal**: Create an IAM Role that trusts the GitHub Action and has permission to create VPCs and EKS clusters.

1.  **Create OIDC Provider** (If not already created):
    ```bash
    aws iam create-open-id-connect-provider \
      --url "https://token.actions.githubusercontent.com" \
      --client-id-list "sts.amazonaws.com" \
      --thumbprint-list "6938fd4d98bab03faadb97b34396831e3780aea1"
    ```

2.  **Create Trust Policy File** (`aws-trust.json`):
    *Replace `ACCOUNT_ID`, `GITHUB_USER`, and `REPO_NAME`.*
    ```json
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
                        "token.actions.githubusercontent.com:sub": "repo:GITHUB_USER/REPO_NAME:*"
                    }
                }
            }
        ]
    }
    ```

3.  **Create IAM Role**:
    ```bash
    aws iam create-role \
      --role-name GitHubAction-Infra-Role \
      --assume-role-policy-document file://aws-trust.json
    ```

4.  **Attach Admin Permissions** (Required for Terraform to create VPC/EKS):
    ```bash
    aws iam attach-role-policy \
      --role-name GitHubAction-Infra-Role \
      --policy-arn arn:aws:iam::aws:policy/AdministratorAccess
    ```
    *(For production, scope this down to specific VPC/EKS/IAM permissions, but provisioning EKS requires broad access)*

---

### 2. Azure Configuration (Workload Identity)

**Goal**: Create an App Registration with `Contributor` access to the Subscription to create AKS clusters.

1.  **Create Application & Service Principal**:
    ```bash
    # Create the App
    APP_ID=$(az ad app create --display-name "GitHubActions-Infra" --query appId -o tsv)
    
    # Create Service Principal
    SP_ID=$(az ad sp create --id $APP_ID --query id -o tsv)
    
    # Assign Contributor Role to the Subscription (Required to create Resource Groups)
    SUBSCRIPTION_ID=$(az account show --query id -o tsv)
    az role assignment create --assignee $APP_ID --role Contributor --scope /subscriptions/$SUBSCRIPTION_ID
    ```

2.  **Create Federated Credential**:
    *Replace `GITHUB_USER` and `REPO_NAME`.*
    ```bash
    cat <<EOF > azure-credential.json
    {
        "name": "github-actions-main",
        "issuer": "https://token.actions.githubusercontent.com",
        "subject": "repo:GITHUB_USER/REPO_NAME:ref:refs/heads/main",
        "description": "Deploy Infra and App",
        "audiences": ["api://AzureADTokenExchange"]
    }
    EOF

    az ad app federated-credential create --id $APP_ID --parameters azure-credential.json
    ```

---

### 3. Google Cloud Configuration (Workload Identity)

**Goal**: Create a Service Account with `Editor` or `Kubernetes Engine Admin` rights.

1.  **Setup Environment Variables**:
    ```bash
    export PROJECT_ID="your-gcp-project-id"
    export POOL_NAME="github-pool"
    export PROVIDER_NAME="github-provider"
    export SA_EMAIL="github-infra-sa@${PROJECT_ID}.iam.gserviceaccount.com"
    export REPO="GITHUB_USER/REPO_NAME"
    ```

2.  **Enable APIs**:
    ```bash
    gcloud services enable container.googleapis.com iam.googleapis.com cloudresourcemanager.googleapis.com
    ```

3.  **Create Service Account & Grant Permissions**:
    ```bash
    gcloud iam service-accounts create github-infra-sa --display-name "GitHub Infra Service Account"

    # Grant Project Editor (to create Clusters, Firewalls, etc)
    gcloud projects add-iam-policy-binding $PROJECT_ID \
      --member="serviceAccount:$SA_EMAIL" \
      --role="roles/editor"
      
    # Allow Impersonation (Workload Identity)
    # See previous guide or run:
    gcloud iam service-accounts add-iam-policy-binding $SA_EMAIL \
      --project=$PROJECT_ID \
      --role="roles/iam.workloadIdentityUser" \
      --member="principalSet://iam.googleapis.com/projects/PROJECT_NUMBER/locations/global/workloadIdentityPools/${POOL_NAME}/attribute.repository/${REPO}"
    ```

---

## 💾 Part 2: Terraform Remote State Setup (Critical)

To run Terraform in CI/CD, you need a place to store the state file.

1.  **AWS**: Create an S3 Bucket (e.g., `tf-state-123`) and DynamoDB table for locking.
    *   Update `infra/aws/main.tf` `backend "s3"` block.
2.  **Azure**: Create a Storage Account and Container.
    *   Update `infra/azure/main.tf` `backend "azurerm"` block.
3.  **GCP**: Create a GCS Bucket.
    *   Update `infra/gcp/main.tf` `backend "gcs"` block.

---

## 🔐 Part 3: GitHub Secrets

Navigate to **Settings** -> **Secrets and variables** -> **Actions**.

### Global Defaults
| Secret | Value |
|---|---|
| `DOCKER_USERNAME` | Docker Hub Username |
| `DOCKER_PASSWORD` | Docker Hub Token |
| `DOCKER_REGISTRY` | `docker.io` |
| `DOCKER_REPOSITORY` | `username/repo` |

### cloud-specific Secrets

**AWS**
*   `AWS_ROLE_TO_ASSUME`: ARN of `GitHubAction-Infra-Role`.
*   `AWS_REGION`: `us-east-1`
*   `EKS_CLUSTER_NAME`: Name of your cluster (must match `infra/aws/main.tf`).

**Azure**
*   `AZURE_CLIENT_ID`: `$APP_ID` from Part 1.
*   `AZURE_TENANT_ID`: Tenant ID.
*   `AZURE_SUBSCRIPTION_ID`: Subscription ID.
*   `AZURE_RESOURCE_GROUP`: Name of the RG (must match `infra/azure/main.tf`).
*   `AKS_CLUSTER_NAME`: Name of the cluster.

**GCP**
*   `GCP_WORKLOAD_IDENTITY_PROVIDER`: Full ID of the provider.
*   `GCP_SERVICE_ACCOUNT`: Email of `github-infra-sa`.
*   `GCP_PROJECT_ID`: **(NEW)** Your GCP Project ID.
*   `GKE_CLUSTER_NAME`: Name of the cluster.
*   `GCP_REGION`: `us-central1`

---

## 🚀 Part 4: Deployment Flow

1.  **Push to `main`**: Triggers the pipeline.
2.  **Job 1: `deploy-infra`**:
    *   Runs `terraform apply` for AWS, Azure, GCP.
    *   Creates/Updates clusters.
3.  **Job 2: `build`**:
    *   Builds Docker container.
4.  **Job 3: `deploy-app`**:
    *   Deploys `k8s/app.yaml` to the newly created availability clusters.

### 🧹 Clean Up

To destroy infrastructure:
There is no automatic destroy pipeline. You must run `terraform destroy` locally or create a manual dispatch workflow.
