terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 4.0"
    }
  }
}

variable "project_id" {
  description = "GCP Project ID" 
}

variable "region" {
  default = "us-central1"
}

variable "cluster_name" {
  default = "gke-demo-cluster"
}

provider "google" {
  project = var.project_id
  region  = var.region
}

# terraform {
#   backend "gcs" {
#     bucket = "tf-state-bucket"
#     prefix = "terraform/state"
#   }
# }

resource "google_service_account" "default" {
  account_id   = "gke-node-sa"
  display_name = "Service Account for GKE Cluster Nodes"
}

resource "google_container_cluster" "primary" {
  name     = var.cluster_name
  location = var.region
  
  # We can't create a cluster with no node pool defined, but we want to only use
  # separately managed node pools. So we create the smallest possible default
  # node pool and immediately delete it.
  remove_default_node_pool = true
  initial_node_count       = 1
}

resource "google_container_node_pool" "primary_preemptible_nodes" {
  name       = "my-node-pool"
  location   = var.region
  cluster    = google_container_cluster.primary.name
  node_count = 1

  node_config {
    preemptible  = true
    machine_type = "e2-medium"

    # Google recommends custom service accounts that have cloud-platform scope and permissions granted via IAM Roles.
    service_account = google_service_account.default.email
    oauth_scopes    = [
      "https://www.googleapis.com/auth/cloud-platform"
    ]
  }
}
