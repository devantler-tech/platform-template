# Architecture

What an instance of this template runs, on which clusters, and how the repository is laid out. For
standing up an instance, start with [`BOOTSTRAP.md`](BOOTSTRAP.md); for the inputs an instance
changes, see [`TEMPLATING.md`](TEMPLATING.md).

## What runs on the cluster

Flux reconciles the manifests under [`k8s/bases/infrastructure/`](../k8s/bases/infrastructure) and
[`k8s/bases/apps/`](../k8s/bases/apps), with provider-specific pieces (Hetzner CCM/CSI, Longhorn,
external-dns, …) under [`k8s/providers/`](../k8s/providers). The exact set depends on the overlay:
local/CI (Docker) deploys the full base set, while the Hetzner/prod overlay leaves out a few
controllers to save resources (noted inline).

### Infrastructure

- **GitOps & config** — Flux Operator, Reloader
- **Networking** — Cilium (CNI + Gateway API), CoreDNS, external-dns (Cloudflare), Hetzner CCM (prod)
- **Certificates** — cert-manager, trust-manager, Cloudflare Origin CA issuer
- **Secrets** — OpenBao + External Secrets Operator (runtime), SOPS + Age (at-rest seeds); see [`secret-rotation.md`](secret-rotation.md)
- **Identity / SSO** — Dex (OIDC) with oauth2-proxy / auth-proxy; see [`oidc-kubectl.md`](oidc-kubectl.md)
- **Policy & runtime security** — Kyverno (admission policy), Kubescape (posture + runtime detection), Tetragon (runtime enforcement); see [`runtime-security.md`](runtime-security.md)
- **Storage** — Longhorn (replicated block / RWX, prod via Hetzner CSI), CloudNativePG (PostgreSQL operator); see [`rwx-storage.md`](rwx-storage.md)
- **Autoscaling** — Cluster Autoscaler (nodes), Vertical Pod Autoscaler, KEDA + KEDA HTTP add-on; see [`node-autoscaling.md`](node-autoscaling.md)
- **Observability** — [Coroot](TEMPLATING.md#observability-coroot-is-the-default) (service health,
  logs, traces and incidents), Flux notifications for failed reconciliations and an
  off-cluster heartbeat; see [`dr/alerting.md`](dr/alerting.md)
- **Backup / DR** — Velero with CloudNativePG backups to S3-compatible storage (Cloudflare R2 in prod); see [`dr/`](dr)
- **Future virtual machines** — Use [Talos Hypervisor](https://www.siderolabs.com/talos-hypervisor) when VM workloads are needed.
- **Testing** — Testkube _(local/CI only; not deployed to prod)_

### Demo apps

- **Homepage** — a dashboard landing page for the platform
- **whoami** — a tiny debug echo service

They are deliberately lightweight, so a new platform has something to look at. To run **your own**
application on the platform, add it as a GitOps **tenant** from its own repository — see
[`TENANTS.md`](TENANTS.md).

## Clusters

> [!TIP]
> All clusters allow scheduling of workloads on control-plane nodes. For homelab
> purposes this is fine; for enterprise use, separate control-plane and worker
> nodes for high availability.

### Local

Local development cluster running on Docker via KSail. Uses Talos with the Docker
provider.

- 1 control-plane node + 3 worker nodes (Docker containers)
- Config: [`ksail.yaml`](../ksail.yaml)

### Production

Cloud cluster running on Hetzner Cloud via KSail’s native Hetzner provider, which
handles Talos boot, the Hetzner CCM/CSI, and the kubeconfig. Provisioned once by the
**Bootstrap** workflow (`ksail cluster create`); thereafter deployed via `v*` tags
through the CD pipeline and validated in the merge queue by the CI pipeline
(`ksail cluster update`).

- 3× Hetzner control planes + static workers + Cluster Autoscaler, fronted by a
  managed Hetzner Cloud Load Balancer
- Config: [`ksail.prod.yaml`](../ksail.prod.yaml)

## How it runs: bootstrap vs. steady state

| Phase                              | Trigger                                                                     | KSail verb                          | Owns                                                      |
|------------------------------------|-----------------------------------------------------------------------------|-------------------------------------|-----------------------------------------------------------|
| **Bootstrap**                      | [`bootstrap.yaml`](../.github/workflows/bootstrap.yaml), run once manually  | `ksail cluster create`              | First provisioning of the cluster + credential write-back |
| **Steady state — validate/deploy** | `ci.yaml` (PR validate + ephemeral Docker system test + merge-queue deploy) | `ksail cluster update` (idempotent) | Day-to-day changes via PRs                                |
| **Steady state — release**         | `cd.yaml` on a `v*` tag                                                     | `ksail cluster update` (idempotent) | Tagged releases to prod                                   |

Bootstrap is **`cluster create`** (a genuine first-provisioning primitive that errors
if the cluster already exists). Steady state is **`cluster update`** (idempotent
drift reconciliation). After bootstrap, you never run it again unless you tear the
cluster down — see [`BOOTSTRAP.md`](BOOTSTRAP.md#teardown).

## Repository layout

Flux reconciles the cluster from the single source of truth in this repository, published as an OCI
image. KSail is used for local development, CI/CD testing, and production deployments. All
environments use the Talos Kubernetes distribution — local/CI on the Docker provider, prod on the
Hetzner provider.

The cluster configuration lives under `k8s/*`:

- [`clusters/`](../k8s/clusters) — cluster-specific configuration per environment.
  - [`base`](../k8s/clusters/base) — shared Flux Kustomizations with sentinel paths (`__CLUSTER__`, `__PROVIDER__`).
  - [`local`](../k8s/clusters/local) — local cluster overlay.
  - [`prod`](../k8s/clusters/prod) — production cluster overlay.
- [`providers/`](../k8s/providers) — provider-specific configuration.
  - [`docker`](../k8s/providers/docker) — Talos + Docker (local development).
  - [`hetzner`](../k8s/providers/hetzner) — Talos + Hetzner (production).
- [`bases/`](../k8s/bases) — shared bases used across clusters and providers.
  - [`infrastructure`](../k8s/bases/infrastructure) — infrastructure components.
  - [`apps`](../k8s/bases/apps) — the demo applications.
  - [`bootstrap`](../k8s/bases/bootstrap) — the foundational **bootstrap layer**: shared substitution variables (`variables-base` ConfigMap + SOPS-encrypted Secret) and cluster-scoped PriorityClasses, reconciled by the `bootstrap` Flux Kustomization before everything that `dependsOn` it.
- [`components/`](../k8s/components) — shared Kustomize components.
  - `helmrelease-flux-defaults` and `helmrelease-drift-detection` are listed by every
    kustomization that owns a HelmRelease, so each base carries them to every consumer.
    They set the install/upgrade retry policy once, and turn on drift
    detection so Flux restores a chart resource that is deleted or edited out of band. A new
    HelmRelease inherits both; do not repeat the remediation block in it.
  - The rest is the shared policy set that only the opt-in provider profiles add: the
    [recommended-labels policy](TEMPLATING.md#add-recommended-workload-labels-at-admission).
    Coroot needs none: it is part of the bases.

### Files and ownership

The tree covers the main paths. Paths marked template-owned are kept current in every instance by
template-sync, so change them in the template. `.templatesyncignore` is the complete list of
instance-owned paths, including exceptions inside template-owned folders, and each instance tailors
them.

```text
k8s/                    # All Kubernetes manifests
  bases/                # Shared base resources (TEMPLATE-OWNED; never edit from an overlay)
    bootstrap/          # Flux post-build substitution variables (base ConfigMap + SOPS secret)
                        #   (its variables-base-* files are instance-owned)
    infrastructure/     # Organized by resource type: controllers/, certificates/, gateway/,
                        #   cluster-policies/, external-secrets/, alerts/, vault-*/ (OpenBao), etc.
    apps/               # App deployments — whoami, homepage
  components/           # Shared Kustomize components: HelmRelease defaults and drift detection
                        #   (listed by every HelmRelease-owning kustomization), plus the
                        #   opt-in profile transformations
  providers/            # Provider-specific overlays (TEMPLATE-OWNED)
    docker/             # Local/CI provider (e.g. disables SPIRE mutual auth)
    hetzner/            # Production provider
  clusters/             # Per-environment overlays
    base/               # Cluster-level Flux Kustomization wiring (TEMPLATE-OWNED:
                        #   bootstrap → infrastructure-controllers → infrastructure → apps)
    local/              # Local cluster overlay (instance-owned bootstrap/variables-*)
    prod/               # Production cluster overlay (instance-owned bootstrap/variables-*)
talos-local/            # Talos machine config patches for Docker (local) — instance-owned
talos/                  # Talos machine config patches for Hetzner (prod): cluster/, control-planes/, workers/ — instance-owned
ksail.yaml              # KSail local cluster config (Talos + Docker, kustomizationFile: clusters/local) — instance-owned
ksail.prod.yaml         # KSail production cluster config (Talos + Hetzner, kustomizationFile: clusters/prod) — instance-owned
hosts                   # Host entries mapping *.platform.lan names to 127.0.0.1 for local access — instance-owned
.sops.yaml              # SOPS encryption rules and Age public keys — instance-owned
.releaserc              # semantic-release configuration
docs/                   # Operator & disaster-recovery runbooks (TEMPLATE-OWNED) — ARCHITECTURE
                        #   (component inventory, clusters, layout; the README links here instead
                        #   of inlining it), BOOTSTRAP, TEMPLATING, TENANTS, node-autoscaling,
                        #   oidc-kubectl, runtime-security, rwx-storage, secret-rotation,
                        #   auto-vpa-migration
  dr/                   # Disaster-recovery runbooks: README, runbook, restore-drill, alerting,
                        #   crypto-custody, openbao, velero-cnpg
```

### Kustomize overlay flow

Each cluster environment references a provider overlay, which patches the shared base
resources. An opt-in profile points the cluster at a provider profile that also pulls in shared
components:

```mermaid
graph LR
  subgraph "Cluster-specific"
    local["clusters/local"]
    prod["clusters/prod"]
  end
  subgraph "Provider-specific"
    docker["providers/docker"]
    hetzner["providers/hetzner"]
  end
  subgraph "Shared"
    bases["bases/*"]
    components["components/*"]
  end
  local --> docker
  prod --> hetzner
  docker --> bases
  hetzner --> bases
  docker -.->|opt-in profiles| components
  hetzner -.->|opt-in profiles| components
```

### Flux Kustomization dependency chain

Flux Kustomizations reconcile sequentially; each layer waits for the previous to
become ready:

```mermaid
graph TB
  bootstrap["bootstrap"]
  controllers["infrastructure-controllers"]
  infra["infrastructure"]
  apps["apps"]
  controllers -- "depends on" --> bootstrap
  infra -- "depends on" --> controllers
  apps -- "depends on" --> infra
```

The Flux Kustomizations live in [`k8s/clusters/base/`](../k8s/clusters/base) with
sentinel `__CLUSTER__` / `__PROVIDER__` values in `spec.path`. Each
`k8s/clusters/<cluster>/` overlay patches the `cluster-meta` ConfigMap with its
`cluster_name` / `provider`, uses kustomize `replacements:` to rewrite those
sentinels, and can patch other settings for that cluster, such as longer timeouts
on the local cluster. Besides the overlay's own `kustomization.yaml`, only the
per-cluster `bootstrap/` directory holds cluster-specific manifests. See [`TEMPLATING.md`](TEMPLATING.md) for the exact set of inputs a new
instance customizes.
