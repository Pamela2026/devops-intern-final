variable "image" {
  type        = string
  description = "Image repository on GHCR (lowercase)."
  default     = "ghcr.io/Pamela2026/devops-intern-final"
}

variable "image_tag" {
  type        = string
  description = "Image tag to deploy: the full commit SHA published by CI. No default on purpose."
}

job "nginx-app" {
  datacenters = ["dc1"]
  type        = "service"

  update {
    max_parallel      = 1
    min_healthy_time  = "10s"
    healthy_deadline  = "2m"
    progress_deadline = "5m"
    health_check      = "checks"
    auto_revert       = true
  }

  group "web" {
    count = 1

    network {
      # Dynamic host port, mapped to container port 8080.
      port "http" {
        to = 8080
      }
    }

    restart {
      attempts = 3
      interval = "5m"
      delay    = "15s"
      mode     = "delay"
    }

    reschedule {
      delay          = "30s"
      delay_function = "exponential"
      max_delay      = "10m"
      unlimited      = true
    }

    service {
      name     = "nginx-app"
      port     = "http"
      provider = "consul"
      tags     = ["web", "nginx"]

      check {
        type     = "http"
        path     = "/healthz"
        interval = "10s"
        timeout  = "2s"
      }
    }

    task "nginx" {
      driver = "docker"

      config {
        image = "${var.image}:${var.image_tag}"
        ports = ["http"]

        # Labels let Promtail attach nomad_job / nomad_alloc_id to log streams.
        labels {
          nomad_job      = "${NOMAD_JOB_NAME}"
          nomad_alloc_id = "${NOMAD_ALLOC_ID}"
          nomad_task     = "${NOMAD_TASK_NAME}"
        }
      }

      resources {
        cpu    = 100 # MHz
        memory = 64  # MB
      }
    }
  }
}
