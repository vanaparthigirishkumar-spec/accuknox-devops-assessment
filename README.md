# Wisecow · Docker, Kubernetes and GitOps

[![Wisecow CI Pipeline](https://github.com/vanaparthigirishkumar-spec/accuknox-devops-assessment/actions/workflows/ci.yaml/badge.svg?branch=main)](https://github.com/vanaparthigirishkumar-spec/accuknox-devops-assessment/actions/workflows/ci.yaml)
[Docker Hub images](https://hub.docker.com/r/girishvanaparthi/wisecow/tags) · [Original Wisecow](https://github.com/nyrahul/wisecow)

**AccuKnox DevOps Trainee assessment · Problem Statement 1**

Wisecow returns a random quotation inside a cow drawn with text. The original Bash server listens on port 4499. This project packages it as a non-root container, runs two replicas on Docker Desktop Kubernetes, and deploys tested images through GitHub Actions and Argo CD.

**Scope.** The verified environment is a local Windows laptop with Linux containers. HTTPS terminates at Traefik using a locally trusted certificate. The browser URL works on the machine running the port forward. Problem Statement 2 (Linux monitoring and application health checks) has been completed and documented below.

## How a change reaches Kubernetes

```mermaid
flowchart TD
    A[Push to main] --> B[GitHub Actions builds and tests Wisecow]
    B -->|Tests pass| C[Publish image to Docker Hub]
    C --> D[Bot commits image SHA to deployment.yaml]
    D --> E[Argo CD reads main]
    E --> F[Kubernetes rolls out two replicas]
    C -->|Pull tagged image| F
```

[The workflow](.github/workflows/ci.yaml) checks Bash syntax, builds the image, starts a temporary container and checks its HTTP response for the cow. Pull requests targeting main run the checks. Pushes publish a commit-tagged image on success. A successful main push also updates `latest` and the Deployment manifest. Kubernetes uses the commit tag so each rollout can be traced to a build.

The deployment job uses the built-in GitHub token to write the manifest. Its push does not recursively start another ordinary push workflow. Argo CD monitors Git from inside the cluster. GitHub-hosted runners do not need a laptop kubeconfig. The Actions job finishes when it pushes the manifest. Check Argo CD and the running application separately to confirm rollout.

## Verified deployment

| Check | Observed result on 26 December 2026 |
|---|---|
| Build commit and deployed image tag | [673c208](https://github.com/vanaparthigirishkumar-spec/accuknox-devops-assessment/commit/673c208d33185e930d41c7c45ce41c146fd79ceb) · `girishvanaparthi/wisecow:673c208d33185e930d41c7c45ce41c146fd79ceb` |
| GitOps change | [a303081](https://github.com/vanaparthigirishkumar-spec/accuknox-devops-assessment/commit/a303081) updated the image in the Deployment |
| Argo CD | Synced to `main` at `a303081`, Healthy, auto-sync enabled |
| Kubernetes | Revision 3, two Pods each 1/1 Running, zero restarts at verification |
| HTTPS | HTTP 200 with a cow and quotation at `https://localhost:8443` through Traefik |

These are results from one verified rollout. Later commits can change the tag, revision and Pod names. Both replicas share one node. This setup demonstrates Pod replacement and rolling updates, not node-level redundancy.

## Run just the container

Use Windows PowerShell with Git and Docker Desktop running in Linux container mode. For a fresh checkout run the following commands once. If the repository already exists, open its root folder instead.

```powershell
git clone -c core.autocrlf=false https://github.com/vanaparthigirishkumar-spec/accuknox-devops-assessment.git
cd accuknox-devops-assessment
```

```powershell
docker build -t wisecow:local .
docker run -d --name wisecow-local -p 127.0.0.1:4499:4499 wisecow:local
docker logs wisecow-local
docker exec wisecow-local id
curl.exe -i --max-time 10 http://127.0.0.1:4499/
```

Expect UID 10001 and an HTTP 200 with a quotation. If port 4499 is already occupied, use `127.0.0.1:4498:4499` and test port 4498. Remove only this temporary container with `docker rm -f wisecow-local`.

## Reproduce the Kubernetes deployment

Run the following from the repository root in PowerShell. The tested stack used Docker Desktop Kubernetes v1.36.1, Helm v4.3.3, mkcert v1.4.4, Traefik v3.8.3 and Argo CD v3.6.7. Use a development cluster you control. Installing controllers creates cluster-level resources. Reuse existing installations where appropriate.

### 1. Select the cluster and deploy the published image

```powershell
kubectl config use-context docker-desktop
kubectl get nodes
kubectl apply -f kubernetes/namespace.yaml
kubectl apply -f kubernetes/deployment.yaml
kubectl apply -f kubernetes/service.yaml
kubectl rollout status deployment/wisecow-deployment -n wisecow --timeout=120s
kubectl get pods -n wisecow -o wide
kubectl get endpointslices -n wisecow -o wide
```

Stop if the intended context is unavailable. The ClusterIP Service selects Pods labelled `app=wisecow` and routes port 80 to 4499. Expect two ready endpoints. The manifests use a published Docker Hub image. A local build alone does not change that image.

### 2. Install Traefik with the corrected namespace configuration

```powershell
helm repo add traefik https://traefik.github.io/charts
helm repo update
helm upgrade --install traefik traefik/traefik --version 43.4.0 -n traefik --create-namespace --set ingressClass.isDefaultClass=false --set service.spec.type=ClusterIP --set "providers.kubernetesIngress.namespaces[0]=wisecow" --set "providers.kubernetesIngress.namespaces[1]=traefik" --set providers.kubernetesCRD.enabled=false --wait --timeout 5m
kubectl get ingressclass
```

Traefik watches the application namespace and its own namespace so it can publish the address of its Service in the Ingress status.

### 3. Configure local TLS

On a personal development machine, `mkcert -install` adds a local certificate authority to the trust store. Run it once if you accept that change. Each reviewer generates their own certificate. Keep private keys, CA keys, passwords, tokens and kubeconfigs outside Git.

```powershell
mkcert -install
$certDir = Join-Path $HOME 'wisecow-certs'
New-Item -ItemType Directory -Force -Path $certDir
mkcert -cert-file "$certDir/wisecow.crt" -key-file "$certDir/wisecow.key" localhost 127.0.0.1 wisecow.local
kubectl create secret tls wisecow-tls -n wisecow --cert="$certDir/wisecow.crt" --key="$certDir/wisecow.key"
kubectl apply -f kubernetes/ingress.yaml
kubectl get ingress -n wisecow
```

If the Secret already exists, check it before generating or replacing keys. The Ingress matches `localhost`. Traefik terminates TLS and forwards HTTP to the backend on port 4499 via the Service configuration.

### 4. Verify HTTPS

Keep this command running in one PowerShell window.

```powershell
kubectl port-forward -n traefik service/traefik 8443:443
```

Open [the local Wisecow page](https://localhost:8443/) or run the following in a second window.

```powershell
curl.exe -i --max-time 10 https://localhost:8443/
```

For Windows Schannel error `CRYPT_E_NO_REVOCATION_CHECK` with this local CA, the verified test used the following command. It tolerates unavailable revocation data for this call while retaining hostname and trust checks.

```powershell
curl.exe -i --ssl-revoke-best-effort --max-time 10 https://localhost:8443/
```

Expect HTTP 200 and a cow inside a `<pre>` block. Ctrl+C in the forwarding window closes local access. Kubernetes continues running.

## Configure continuous deployment

For local reproduction only, the previous sections are sufficient. For GitOps, use the project's Argo CD manifests on an authorized development cluster. Inspect the repository URL, branch and allowed destinations before enabling automatic synchronization.

```powershell
helm repo add argo https://argoproj.github.io/argo-helm
helm repo update
helm upgrade --install argocd argo/argo-cd --version 10.20.14 -n argocd --create-namespace --set dex.enabled=false --set notifications.enabled=false --set applicationSet.enabled=false --wait --timeout 10m
kubectl get pods -n argocd
kubectl apply -f argocd/project.yaml
kubectl apply -f argocd/application.yaml
kubectl get applications -n argocd
```

The observed installation also ran an ApplicationSet controller. Wisecow uses a single Application. The project restricts this application to the configured Git repository, in-cluster destination and Wisecow Deployment, Service and Ingress. The namespace and TLS Secret are managed separately. Self-healing is enabled and automatic pruning is disabled.

### Run CI/CD from a fork

1. Set your own repository URL in both Argo CD files before applying them. Point the project and application to the same Git repository.
2. Use your Docker Hub namespace in the workflow's image name, the image replacement pattern and the Deployment. Publish a starting tag before deploying it.
3. Configure GitHub Actions repository secrets `DOCKERHUB_USERNAME` and `DOCKERHUB_TOKEN`. Use a scoped token with push access and no delete permission. Never put its value in YAML.
4. Ensure repository policies permit the deployment job's `contents: write` permission and bot push to main. Keep deployment writes limited to trusted main pushes. A protected branch may require a pull-request-based change process instead.
5. Push a change and verify both Actions jobs. Wait for Argo CD to sync the bot commit. Check the deployed tag, rollout and HTTPS response. Pull the bot commit before editing again.

```powershell
kubectl get applications -n argocd
kubectl get deployment wisecow-deployment -n wisecow -o jsonpath="{.spec.template.spec.containers[0].image}"
kubectl rollout status deployment/wisecow-deployment -n wisecow --timeout=120s
kubectl get pods -n wisecow
git pull --ff-only origin main
```

## Troubleshooting and limitations

| Symptom | What worked or what to check |
|---|---|
| PowerShell rejects `RUN` or `apt-get` | Put Linux build instructions in the Dockerfile and run `docker build` in PowerShell. |
| Minikube context missing | The verified cluster is `docker-desktop`. Minikube is optional. |
| Direct port forward times out or resets | The original Netcat loop serves connections sequentially. Test from inside Kubernetes, then use Traefik for browser access. The earlier reset's exact cause was not proven. |
| Argo CD shows Synced and Progressing | Traefik logs showed its own Service outside watched namespaces. Watching both namespaces restored the address and Healthy status. |
| Local port already in use | Test the existing forward before starting another. Restart it after the targeted Pod is replaced if needed. |
| Argo CD dashboard has an untrusted certificate | The dashboard uses its own TLS Secret. For this local setup, labelling the argocd-server-tls Secret with `app.kubernetes.io/part-of=argocd` triggered a successful certificate reload. |
| Deployment still uses an older tag | Compare the latest successful build, the bot commit in Git, Argo CD revision and running image. A published tag alone does not cause a rollout. |

The deployment currently uses no application-specific readiness or liveness probe. A Ready Pod alone does not prove HTTP works. Test the endpoint after changes. The local URL is not a public hosting endpoint.

## Files and attribution

| Path | Purpose |
|---|---|
| [wisecow.sh](wisecow.sh) | Original application using Bash, fortune, cowsay and Netcat |
| [Dockerfile](Dockerfile) and [.dockerignore](.dockerignore) | Ubuntu image, dependencies, non-root execution and build context |
| [kubernetes/](kubernetes/) | Namespace, Deployment, Service and Ingress |
| [argocd/](argocd/) | AppProject and Application |
| [ci.yaml](.github/workflows/ci.yaml) | CI checks, Docker publishing and GitOps manifest update |

DevOps implementation by [vanaparthigirishkumar-spec](https://github.com/vanaparthigirishkumar-spec). Original application by [nyrahul and contributors](https://github.com/nyrahul/wisecow). The original Bash script is preserved. See the existing [Apache License 2.0](LICENSE).


---

# Problem Statement 2 - Bash Scripting and Monitoring

Two objectives from the AccuKnox DevOps Trainee Practical Assessment were implemented using Bash on Ubuntu Linux (WSL 2).

## 1. System Health Monitoring Script

**Source code:** [system_health.sh](scripts/system_health.sh)

This script monitors Linux system resources and generates console alerts whenever predefined thresholds are exceeded.

### Features

- CPU utilization monitoring using /proc/stat
- Memory utilization monitoring
- Root filesystem disk utilization monitoring
- Process count monitoring
- Configurable alert thresholds
- Timestamp and hostname reporting
- Console alerts and meaningful exit codes

### Default Thresholds

| Resource | Threshold |
|---|---|
| CPU Usage | 80% |
| Memory Usage | 80% |
| Disk Usage | 85% |
| Process Count | 300 |

### Execution

Run from the repository root in a Linux terminal.

    chmod +x scripts/system_health.sh
    bash scripts/system_health.sh

### Testing Alert Generation

    MEMORY_THRESHOLD=10 DISK_THRESHOLD=1 PROCESS_THRESHOLD=5 bash scripts/system_health.sh

The script performs a single health check per execution. Thresholds can be overridden through environment variables.

### Test Evidence

![System Health Monitoring](screenshots/system-health-results.jpg)

## 2. Application Health Checker

**Source code:** [app_health.sh](scripts/app_health.sh)

This script checks application availability by sending HTTP or HTTPS requests and evaluating response status codes.

### Features

- Configurable application URL
- HTTP and HTTPS support
- HTTP response code validation
- Connection failure detection
- Three-second connection timeout
- Ten-second overall request timeout
- Input validation and exit codes

### Execution

    chmod +x scripts/app_health.sh
    bash scripts/app_health.sh http://127.0.0.1:18765/

### Local Testing

Start a temporary HTTP server in one Linux terminal.

    TEST_DIR=$(mktemp -d)
    python3 -m http.server 18765 --bind 127.0.0.1 --directory "$TEST_DIR"

Run the following commands from the repository root in another Linux terminal.

    bash scripts/app_health.sh http://127.0.0.1:18765/
    bash scripts/app_health.sh http://127.0.0.1:18765/missing

Stop the temporary server using Ctrl+C in the first terminal and repeat the first health check to verify connection failure detection.

### Expected Results

| Scenario | Status | Exit Code |
|---|---|---|
| HTTP 2xx | UP | 0 |
| HTTP 404 | DOWN | 1 |
| HTTP 500 | DOWN | 1 |
| Connection failure | DOWN | 1 |
| Request timeout | DOWN | 1 |
| Invalid input | Usage error | 2 |

### Test Evidence

![Application Health Checker](screenshots/application-health-check.png)

## Functional Test Results

| Test Case | Result |
|---|---|
| Normal system health monitoring | PASS |
| Memory threshold alert | PASS |
| Disk threshold alert | PASS |
| Process threshold alert | PASS |
| HTTP 200 response | PASS |
| HTTP 404 response | PASS |
| Application unavailable | PASS |

## Prerequisites

- Linux operating system
- Bash
- curl
- awk
- procps and coreutils
- Python 3 for local HTTP testing

