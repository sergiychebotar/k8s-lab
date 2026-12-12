locals {
  ns = "goalert"
}

resource "kubernetes_namespace_v1" "this" {
  metadata { name = local.ns }
}


resource "kubernetes_service_v1" "postgres" {
  metadata {
    name      = "postgres"
    namespace = local.ns
  }
  spec {
    selector = { app = "postgres" }
    port { port = 5432 }
  }
}

resource "random_password" "db" {
  length  = 24
  special = false # щоб не екранувати в URL
}

resource "random_password" "enc_key" {
  length  = 32
  special = false
}

# ---------- Postgres ----------
resource "kubernetes_stateful_set_v1" "postgres" {
  metadata {
    name      = "postgres"
    namespace = local.ns
  }
  spec {
    service_name = "postgres"
    replicas     = 1
    selector { match_labels = { app = "postgres" } }

    template {
      metadata { labels = { app = "postgres" } }
      spec {
        container {
          name  = "postgres"
          image = "postgres:17"
          port { container_port = 5432 }

          env {
            name  = "POSTGRES_USER"
            value = "goalert"
          }
          env {
            name  = "POSTGRES_DB"
            value = "goalert"
          }
          env {
            name  = "PGDATA"
            value = "/var/lib/postgresql/data/pgdata"
          }
          env {
            name = "POSTGRES_PASSWORD"
            value_from {
              secret_key_ref {
                name = kubernetes_secret_v1.goalert.metadata[0].name
                key  = "POSTGRES_PASSWORD"
              }
            }
          }
          volume_mount {
            name       = "data"
            mount_path = "/var/lib/postgresql/data"
          }
        }
      }
    }

    volume_claim_template {
      metadata { name = "data" }
      spec {
        access_modes = ["ReadWriteOnce"]
        resources { requests = { storage = "1Gi" } }
      }
    }
  }
}

resource "kubernetes_secret_v1" "goalert" {
  metadata {
    name      = "goalert"
    namespace = kubernetes_namespace_v1.this.metadata[0].name
  }
  data = {
    POSTGRES_PASSWORD           = random_password.db.result
    GOALERT_DB_URL              = "postgres://goalert:${random_password.db.result}@postgres:5432/goalert?sslmode=disable"
    GOALERT_DATA_ENCRYPTION_KEY = random_password.enc_key.result
  }
}

# ---------- GoAlert ----------
resource "kubernetes_deployment_v1" "goalert" {
  metadata {
    name      = "goalert"
    namespace = local.ns
  }
  spec {
    replicas = 1
    selector { match_labels = { app = "goalert" } }

    template {
      metadata { labels = { app = "goalert" } }
      spec {
        container {
          name  = "goalert"
          image = var.goalert_image
          port { container_port = 8081 }

          env_from {
            secret_ref { name = kubernetes_secret_v1.goalert.metadata[0].name }
          }
          env {
            name  = "GOALERT_LISTEN"
            value = ":8081"
          }
          env {
            name  = "GOALERT_PUBLIC_URL"
            value = var.public_url
          }

          readiness_probe {
            tcp_socket {
              port = 8081
            }
            initial_delay_seconds = 5
          }
        }
      }
    }
  }
  depends_on = [kubernetes_stateful_set_v1.postgres, kubernetes_service_v1.postgres]
}

resource "kubernetes_service_v1" "goalert" {
  metadata {
    name      = "goalert"
    namespace = local.ns
  }
  spec {
    selector = { app = "goalert" }
    port {
      port        = 8081
      target_port = 8081
    }
  }
}