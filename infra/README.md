# Terraform: Infrastructure as Code

This directory contains Terraform configurations to provision Kubernetes clusters on AWS, Azure, and GCP. The CI/CD pipeline (`.github/workflows/deploy.yaml`) is configured to run `terraform apply` before deploying the application.

## Directory Structure

*   `aws/`: Provisions an EKS cluster + VPC.
*   `azure/`: Provisions an AKS cluster + Resource Group.
*   `gcp/`: Provisions a GKE cluster.

## ⚠️ Important: State Management

For a **production** environment, you must configure a **remote backend** to store the `terraform.tfstate` file safely (e.g., in S3, Azure Blob Storage, or GCS).

1.  Create the storage bucket/container manually in your cloud console.
2.  Uncomment the `backend` block in each `main.tf` file.
3.  Update the `bucket`, `key`, and `region` values.

Example `backend` block (AWS):
```hcl
terraform {
  backend "s3" {
    bucket = "my-company-terraform-state"
    key    = "multi-cloud-app/aws/terraform.tfstate"
    region = "us-east-1"
  }
}
```

## Inputs

The pipeline passes environment variables to Terraform. If you need to customize variables (like region or cluster name), you can:
1.  Edit `variables.tf` (or the top of `main.tf`).
2.  Add `TF_VAR_variable_name` to the GitHub Actions `env` block.
