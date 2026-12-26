terraform {
  required_providers {
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.38.0"
    }
  }
}

provider "kubernetes" {
  config_path    = pathexpand("~/.kube/config")
  config_context = "kind-devastation"
}

variable "image" {
  type = string
}

module "crucible" {
  source = "./.deva-service"

  namespace         = "crucible"
  manage_namespace  = false
  name              = "crucible"
  host              = "crucible.deva.station"
  image             = var.image
  replicas          = 1
  container_port    = 8080
  health_check_path = "/up"

  env = {
    RAILS_ENV           = "production"
    HTTP_PORT           = "8080"
    PGHOST              = "postgres"
    REDIS_URL           = "redis://redis:6379/0"
    SOLID_QUEUE_IN_PUMA = "true"
    OVERLAY_BUILDER_HOST = "overlay-builder"
  }

  secret_env = {
    for key in ["BACKEND_DATABASE_PASSWORD", "SECRET_KEY_BASE"] :
    key => { name = "crucible-runtime", key = key }
  }
}
