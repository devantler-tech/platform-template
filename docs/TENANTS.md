# Onboarding a GitOps tenant

The platform ships with a few lightweight **demo apps** (homepage, whoami)
in [`k8s/bases/apps/`](../k8s/bases/apps). To run **your own** application on the
platform, add it as a **tenant**: an application that runs on the cluster but lives in
its **own repository**. The tenant repo builds a container image and publishes its
Kubernetes manifests as a **signed OCI artifact** to a registry; the platform pulls
that artifact with a Flux `OCIRepository` + `Kustomization` and runs it in a
dedicated, locked-down namespace.

There are two halves to onboarding, in two repos:

1. **The tenant repo** — created from the
    [`application-template`](https://github.com/devantler-tech/application-template)
    with platform tenancy, which ships the shared CI/CD plumbing and keeps it current via
    [template-sync](https://github.com/AndreasAugustin/actions-template-sync).
2. **The platform registration** — a small directory in *this* repo under
    `k8s/bases/apps/<tenant>/` that grants the tenant a namespace, identity, RBAC,
    network policy, and the Flux resources that pull its artifact.

> Use one of the bundled demo apps in [`k8s/bases/apps/`](../k8s/bases/apps) (e.g.
> `whoami/`) as a starting reference for the platform-side registration directory.

## 1. Create the tenant repository

Creating a repository from the template is not enabled yet: `application-template`
becomes a GitHub template with
[application-template#211](https://github.com/devantler-tech/application-template/issues/211),
and both ways below work from then on.

Create the repo from the template with **“Use this template”** (GitHub UI) and clone
it, or create and clone it in one step:

```sh
gh repo create <your-org>/<tenant> \
  --template devantler-tech/application-template --private --clone
cd <tenant>
```

Then, in that checkout, lay down its stack and the tenancy with
`scripts/scaffold.sh <go|dotnet|svelte|none> --tenancy <tenant>`.

The template gives you the shared plumbing it keeps in sync (`cd.yaml`,
`release.yaml`, `template-sync.yaml`, `CLAUDE.md`, `zizmor.yml`) plus scaffolding you
then customize and own (`AGENTS.md`, `ci.yaml`, `Dockerfile`, `deploy/`, `.releaserc`,
`.gitignore`, `.github/dependabot.yml`). See the template’s `README.md` for the exact
owned-vs-synced split.

## 2. Fill in your stack

- **Application code + `Dockerfile`** — your app, building to a container that listens
  on the port your `deploy/` manifests expose.
- **`deploy/`** — your Kubernetes manifests (`kustomization.yaml`, `deployment.yaml`,
  `service.yaml`, `http-route.yaml`, an optional CloudNativePG `cluster.yaml`, and —
  when the app needs secrets — a namespaced `SecretStore` + `ExternalSecret` sourcing
  them from OpenBao; see §3).
  - The `HTTPRoute` attaches to the shared platform Gateway:
    `parentRefs: [{ name: platform, namespace: kube-system, sectionName: https }]`.
  - **The Deployment’s container `name` MUST equal the repository name.** `cd.yaml`
    publishes via the platform’s signed-publish path and pins the freshly-built image
    digest into the container named after the repo (see §4).
- **`ci.yaml`** — replace the example job with your stack’s lint/test/build, kept
  behind the `aggregate-job-checks` required-checks gate.
- **`.templatesyncignore`** — list every file in the repo that *you* own so
  template-sync never overwrites it (your `AGENTS.md`, `ci.yaml`, `Dockerfile`,
  `deploy/`, `.releaserc`, `.gitignore`, `.github/dependabot.yml`, `README.md`,
  `LICENSE`, and the `.templatesyncignore` itself). Everything the template ships that
  is not ignored is kept in sync.

## 3. Secrets

Tenant app secrets come from **OpenBao** via **External Secrets** — not SOPS.

- **Store the values in OpenBao** (KV v2, mount `secret`) under your tenant prefix
  `apps/<tenant>/*`, out of band (OpenBao UI/CLI).
- **In `deploy/`**, add a **namespaced `SecretStore`** (`kind: SecretStore`) and an
  `ExternalSecret` that reads `apps/<tenant>/*` and materializes a native Secret.
  Tenants must use a *namespaced* store, never the shared `ClusterSecretStore` — the
  Kyverno policy `restrict-tenant-secret-stores` enforces this. The template ships
  ready-to-edit `secretstore.yaml` + `externalsecret.yaml`.
- **Platform-side (one-time per tenant)**, in
  [`vault-config/job.yaml`](../k8s/bases/infrastructure/vault-config/job.yaml): add an
  `app-<tenant>-readonly` policy scoped to `secret/data/apps/<tenant>/*` and a
  Kubernetes auth role binding the tenant’s ServiceAccount to it. The tenant’s `edit`
  RoleBinding already aggregates the `external-secrets-tenant-edit` ClusterRole, so it
  may manage its own `SecretStore`/`ExternalSecret`.
- The release and template-sync workflows get a **GitHub App token** from the
  devantler-tech GitHub token broker, so a tenant repository sets no App variable or
  secret for them; each calling job grants `id-token: write` instead. The broker serves
  only the `main` branch of repositories in the devantler-tech organization, so these
  workflows work only in devantler-tech tenant repositories, and manual runs start from
  `main`. A tenant repository elsewhere replaces them with workflows that use its own
  credentials, and lists each file it changes in its `.templatesyncignore`; for template
  sync, that means setting `use-app-token: false`. See
  [`BOOTSTRAP.md`, section 2](BOOTSTRAP.md#2-release-the-to-do-scan-and-template-sync-use-the-token-broker).

## 4. How publishing & trust fit together

On every release tag, the tenant’s `cd.yaml` runs the
[`publish-app` action](https://github.com/devantler-tech/.github/tree/main/actions/publish-app).
The action builds and pushes the image, pins its digest into
`deploy/deployment.yaml`, pushes the manifests as an OCI artifact, and
**cosign-signs** both (keyless, via GitHub OIDC). The platform’s `OCIRepository` (§5)
**verifies** that signature against the tenant’s `cd.yaml` identity on the release tag. Only artifacts
produced by that trusted workflow are ever reconciled onto the cluster.

> Tags come from `release.yaml` → semantic-release: merge Conventional-Commit PRs to
> `main` and a `vX.Y.Z` tag (and thus a publish) follows automatically.

## 5. Register the tenant on the platform

Add `k8s/bases/apps/<tenant>/` with:

| File                         | Purpose                                                                                        |
|------------------------------|------------------------------------------------------------------------------------------------|
| `kustomization.yaml`         | Kustomize entrypoint listing the resources in this directory                                   |
| `namespace.yaml`             | Namespace, `pod-security.kubernetes.io/enforce: restricted`                                    |
| `service-account.yaml`       | SA with `automountServiceAccountToken: false` + `imagePullSecrets: [ghcr-auth]`                |
| `role-binding.yaml`          | Binds the SA to the `edit` ClusterRole in the namespace                                        |
| `cilium-network-policy.yaml` | Cilium policy: ingress from the Gateway on the app port; egress DNS (+ CNPG/metrics if needed) |
| `secret-ghcr-auth.enc.yaml`  | SOPS-encrypted registry pull secret (`ghcr-auth`)                                              |
| `oci-repository.yaml`        | `OCIRepository` (semver `>=1.0.0`, cosign `verify`)                                            |
| `flux-kustomization.yaml`    | Flux `Kustomization` (prune, `serviceAccountName: <tenant>`)                                   |

In `oci-repository.yaml`, set the `name`/`namespace`/`url`
(`oci://ghcr.io/<owner>/<tenant>/manifests`) and keep the `verify` block matching the
tenant’s `.github/workflows/cd.yaml` on its release tags. External Secrets delivers
tenant secrets from OpenBao (§3), so this artifact requires no Flux `spec.decryption`.

Finally, add the directory to
[`k8s/bases/apps/kustomization.yaml`](../k8s/bases/apps/kustomization.yaml):

```yaml
resources:
  - <tenant>/
```

Open the change as a PR; once merged, Flux reconciles the new tenant.

## 6. Staying current

template-sync opens a PR in the tenant whenever the template’s shared plumbing changes
(a bumped action pin, a workflow fix, an updated convention). Review and merge it like
any dependency update — your owned files are untouched.
