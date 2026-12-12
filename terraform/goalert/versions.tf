terraform {
  required_providers {
    kubernetes = { source = "hashicorp/kubernetes", version = "~> 2.35" }
    random     = { source = "hashicorp/random",     version = "~> 3.6" }
  }
}

provider "kubernetes" {
  config_path    = "~/.kube/config"
  config_context = "kind-dev"
}