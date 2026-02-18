# Only ArgoCD is installed via Terraform
# All other charts are managed by ArgoCD itself

resource "helm_release" "argocd" {
    name             = "argocd"
    namespace        = "argocd"
    create_namespace = true
    repository       = "https://argoproj.github.io/argo-helm"
    chart            = "argo-cd"
    version          = "7.7.5" # pin version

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
            configs = {
                params = {
                    "server.insecure" = true
                }
            }
        })
    ]
}