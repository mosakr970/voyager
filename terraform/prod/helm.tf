# Only ArgoCD is installed via Terraform
# All other charts are managed by ArgoCD itself

resource "helm_release" "argocd" {
    name             = "argocd"
    namespace        = "argocd"
    create_namespace = true
    repository       = "https://argoproj.github.io/argo-helm"
    chart            = "argo-cd"
    version          = "7.7.5" # pin version
    timeout          = 600

    values = [
        yamlencode({
            global = {
                nodeSelector = {
                    pool = "tools"
                }
                tolerations = [
                    {
                        key      = "dedicated"
                        value    = "tools"
                        effect   = "NoSchedule"
                        operator = "Equal"
                    }
                ]
            }
            server = {
                service = {
                    type = "LoadBalancer"
                    annotations = {
                        "networking.gke.io/load-balancer-type" = "Internal"
                    }
                }
                extraArgs = ["--insecure"] # TLS terminated at LB
            }
            repoServer = {
                resources = {
                    requests = {
                        memory = "512Mi"
                    }
                    limits = {
                        memory = "1Gi"
                    }
                }
                env = [
                    {
                        name  = "ARGOCD_EXEC_TIMEOUT"
                        value = "5m"
                    },
                    {
                        name  = "ARGOCD_GIT_ATTEMPTS_COUNT"
                        value = "3"
                    }
                ]
            }
            configs = {
                params = {
                    "server.insecure" = true
                }
                cm = {
                    "resource.customizations.health.external-secrets.io_ExternalSecret" = <<-LUA
                        hs = {}
                        if obj.status ~= nil then
                          if obj.status.conditions ~= nil then
                            for i, condition in ipairs(obj.status.conditions) do
                              if condition.type == "Ready" and condition.status == "True" then
                                hs.status = "Healthy"
                                hs.message = condition.message
                                return hs
                              end
                              if condition.type == "Ready" and condition.status == "False" then
                                hs.status = "Degraded"
                                hs.message = condition.message
                                return hs
                              end
                            end
                          end
                        end
                        hs.status = "Progressing"
                        hs.message = "Waiting for ExternalSecret"
                        return hs
                    LUA
                    "resource.customizations.health.external-secrets.io_ClusterSecretStore" = <<-LUA
                        hs = {}
                        if obj.status ~= nil then
                          if obj.status.conditions ~= nil then
                            for i, condition in ipairs(obj.status.conditions) do
                              if condition.type == "Ready" and condition.status == "True" then
                                hs.status = "Healthy"
                                hs.message = condition.message
                                return hs
                              end
                              if condition.type == "Ready" and condition.status == "False" then
                                hs.status = "Degraded"
                                hs.message = condition.message
                                return hs
                              end
                            end
                          end
                        end
                        hs.status = "Progressing"
                        hs.message = "Waiting for ClusterSecretStore"
                        return hs
                    LUA
                }
            }
        })
    ]
}