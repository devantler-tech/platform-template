# Platform Template ☸️⛴️

A GitHub template for running your own Kubernetes platform on Hetzner Cloud, where every change is
made through Git. It is for homelab owners and small teams who want a production-grade cluster —
networking, certificates, secrets, single sign-on, security, storage, databases, observability and
backups already wired together — stood up by one unattended workflow run.

It is the reusable, automatically bootstrapped form of
[`devantler-tech/platform`](https://github.com/devantler-tech/platform).

<!-- cspell:words accDescr -->

```mermaid
flowchart TD
    accTitle: Three ways to try Platform Template
    accDescr: A copy of the template can be checked without a cluster, run on Docker, or bootstrapped on Hetzner. After production bootstrap, reviewed Git changes drive deployments.
    copy[Copy the template] --> check[Check]
    copy --> local[Local]
    copy --> prod[Hetzner]
    prod --> deploy[Deploy from Git]
```

[Check the manifests](#check-it-without-a-cluster) with Git and KSail before starting a cluster,
or [run a local cluster](#local-development) on Docker. For production,
[run Bootstrap](#quick-start) to provision on Hetzner, then deploy changes through reviewed pull requests.

## What you get

- **A cluster that follows Git** — [Flux](https://fluxcd.io) applies what is merged, so every
  change to the cluster is a reviewed pull request. This way of working is called GitOps.
- **One tool for every environment** — [KSail](https://github.com/devantler-tech/ksail) creates
  and updates the clusters. All of them run [Talos Linux](https://www.talos.dev), a minimal
  operating system built only to run Kubernetes: on Docker on your machine and in CI, on Hetzner
  Cloud in production.
- **The services an app needs, already running** — Cilium networking and Gateway API, cert-manager
  certificates, OpenBao secrets, Dex single sign-on, Kyverno policies, Longhorn storage,
  CloudNativePG databases, Coroot observability with Slack alerting, and Velero backups.
- **Changes tested before they deploy** — CI validates every pull request and system-tests it on
  a throwaway cluster before the merge queue deploys it to production.
- **Your apps from their own repositories** — run an application as a *tenant* that deploys from
  its own repository; see [`docs/TENANTS.md`](docs/TENANTS.md).

The full component list, the cluster sizes and the repository layout are in
[`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).

## Quick start

The [Bootstrap workflow](.github/workflows/bootstrap.yaml) takes a new repository to a running
Hetzner cluster with live DNS, unattended:

1. **Use this template** → **Create a new repository** on GitHub.
2. **Install a GitHub App** on the new repository with the
    [four permissions it needs](docs/BOOTSTRAP.md#1-install-the-bootstrap-github-app), and add its
    `APP_ID` as a Variable and its `APP_PRIVATE_KEY` as a Secret. The bootstrap writes the cluster's
    credentials back as secrets, which the default `GITHUB_TOKEN` is not allowed to do.
    [Release, the to-do scan and the weekly template sync](docs/BOOTSTRAP.md#2-release-the-to-do-scan-and-template-sync-use-the-token-broker)
    need no App of their own in Devantler Tech repositories. In other repositories, the to-do
    scan works with `GITHUB_TOKEN` and the release workflow explains how to release manually.
    The weekly template sync needs one GitHub setting there, which the guide names.
3. **Add your Variables and Secrets** — Variables such as `DOMAIN`, `CLOUDFLARE_ZONE`,
    `ADMIN_EMAIL` and `HETZNER_LOCATION`, and Secrets such as `HCLOUD_TOKEN` and
    `CLOUDFLARE_API_TOKEN`; [the full list](docs/BOOTSTRAP.md#configuration) says what each one is
    and where to get it. The bootstrap generates `SOPS_AGE_KEY`, `KUBE_CONFIG` and `TALOS_CONFIG`
    itself.
4. **Run it** — Actions → **🌱 Bootstrap** → *Run workflow*, choose `prod`, and type `yes`.

From then on, merging a pull request deploys through the merge queue, and pushing a `v*` tag
deploys through the CD pipeline. [`docs/BOOTSTRAP.md`](docs/BOOTSTRAP.md) is the full guide,
including verification, teardown and troubleshooting.

Do you use an AI assistant? It reads [`AGENTS.md`](AGENTS.md#maintenance). Name the people it may
trust there, and change the rules to fit how you work.

## Check it without a cluster

Before you create anything, you can confirm that the scaffold in a fresh copy is sound. This needs
only Git, [KSail](https://github.com/devantler-tech/ksail) and network access to download public charts
and policies: no cluster, Docker engine, cloud account or secret.

```bash
git clone https://github.com/devantler-tech/platform-template.git
cd platform-template
ksail --config ksail.yaml workload validate
```

It builds every manifest for the local cluster, fills in the variables and checks each resource
against its schema. After a few minutes it prints a line such as `✔ 255 files validated` (the
number changes with the scaffold) and exits 0.

Lines that start with `⚠` never fail the check. Read them like this:

- `not evaluable offline`: one of the cluster's policies needs a running cluster to give an answer.
- `failed (audit)`: a manifest breaks one of the cluster's policies. That policy only reports and
  never blocks, and the line says how to fix the manifest or exempt it.

The check proves that the manifests are well formed, not that a cluster built from them is healthy;
for that, continue with *Local development* below.

## Local development

You need neither Hetzner nor the Bootstrap workflow to develop locally: the local cluster runs on
Docker. Install [Docker](https://docs.docker.com/get-docker/) and
[KSail](https://github.com/devantler-tech/ksail).

Docker must run on Linux kernel 6.15 or newer, because Talos 1.14 does not start in a container on
an older one ([siderolabs/talos#14476](https://github.com/siderolabs/talos/issues/14476)). On macOS
and Windows, that is the kernel of Docker's virtual machine. Check yours with
`docker info --format '{{.KernelVersion}}'`.

A fresh copy has placeholder secrets that are not encrypted yet. Replace them before the first
start, with [age](https://github.com/FiloSottile/age) and [SOPS](https://github.com/getsops/sops):

1. Create a key with `age-keygen -o keys.txt` in the folder where SOPS looks for it:
    `~/.config/sops/age/` on Linux, `~/Library/Application Support/sops/age/` on macOS.
2. Replace every `<INSTANCE_AGE_PUBLIC_KEY>` in [`.sops.yaml`](.sops.yaml) with the public key it
    prints.
3. Replace the `REPLACE_ME` values in `k8s/bases/bootstrap/` and `k8s/clusters/local/bootstrap/`;
    [`docs/TEMPLATING.md`](docs/TEMPLATING.md) explains them. Generate three of them:
    `openssl rand -base64 32 | tr -- '+/' '-_'` for `oauth2_proxy_cookie_secret`, and
    `openssl rand -hex 32` for each of `dex_client_secret` and `flux_web_client_secret`. Backups stay
    on the local cluster, so generate the `r2_*` access key and secret too, each with
    `openssl rand -hex 16`, and use the same pair in both secret files.
4. Replace `example-org` under `k8s/` with your GitHub organization. To sign in to the services, you
    must be in its `platform` team.
5. Encrypt both secret files before you commit anything:

    ```bash
    sops -e -i k8s/bases/bootstrap/variables-base-secret.enc.yaml
    sops -e -i k8s/clusters/local/bootstrap/variables-cluster-secret.enc.yaml
    ```

Keep these edits on a branch of their own. The Bootstrap workflow fills in the same placeholders
itself, and fails on a branch where they are already replaced.

Then create the cluster and deploy to it:

```bash
ksail cluster create
ksail workload push
ksail workload reconcile
```

KSail maps ports 80 and 443 to localhost (see [`ksail.yaml`](ksail.yaml)), so services open at
`https://platform.lan` and `https://<service>.platform.lan` once you add the entries from
[`hosts`](hosts) to your system's hosts file. Local certificates come from a self-signed CA that
cert-manager generates, so trust that CA to avoid browser warnings.

Validate manifests before you push, which is faster than a cluster test:

```bash
ksail workload validate                          # local cluster
ksail --config ksail.prod.yaml workload validate # production cluster
```

Tear the cluster down with `ksail cluster delete`.

## Documentation

- [`CONTRIBUTING.md`](CONTRIBUTING.md) — sending an improvement to this template: a first change, the local checks and what a pull request needs.
- [`ARCHITECTURE.md`](docs/ARCHITECTURE.md) — what runs on the cluster, the local and production clusters, and how the repository is laid out.
- [`BOOTSTRAP.md`](docs/BOOTSTRAP.md) — the end-to-end bootstrap guide: prerequisites, Variables and Secrets, run, verify, teardown, troubleshooting.
- [`TEMPLATING.md`](docs/TEMPLATING.md) — the inputs the bootstrap renders, and how to change them later or for a new environment.
- [`TENANTS.md`](docs/TENANTS.md) — adding a tenant: an app that runs on the platform from its own repository.
- [`secret-rotation.md`](docs/secret-rotation.md) — how secrets flow (SOPS → OpenBao → External Secrets) and how they rotate.
- [`node-autoscaling.md`](docs/node-autoscaling.md) — how the Cluster Autoscaler is configured on Hetzner.
- [`oidc-kubectl.md`](docs/oidc-kubectl.md) — signing `kubectl` in to the cluster with OIDC.
- [`runtime-security.md`](docs/runtime-security.md) — runtime threat detection (Kubescape) and enforcement (Tetragon).
- [`rwx-storage.md`](docs/rwx-storage.md) — Longhorn replicated and shared (RWX) storage.
- [`dr/`](docs/dr) — disaster-recovery runbooks: backup and restore drills, OpenBao key custody, Velero + CloudNativePG, alerting.

## Credits

Derived from [`devantler-tech/platform`](https://github.com/devantler-tech/platform),
built with [KSail](https://github.com/devantler-tech/ksail),
[Flux](https://fluxcd.io), [Talos Linux](https://www.talos.dev), and the open-source
projects listed in [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).

Platform Template is made by [Devantler Tech](https://devantler.tech/), a small software business in Denmark.
We also build [web apps](https://devantler.tech/web-apps/) and
[integrations](https://devantler.tech/integrations/) for others at a fixed price.

## License

See [`LICENSE`](LICENSE). Security policy: [`SECURITY.md`](SECURITY.md).
