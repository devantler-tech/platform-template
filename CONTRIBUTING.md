# Contributing to the platform template

Improvements to the shared scaffold are welcome: a clearer explanation, a corrected manifest, a
safer default or a focused check. Discuss anything substantial in an
[issue](https://github.com/devantler-tech/platform-template/issues) first.

This guide is for the **public upstream template**, not for a platform created from it. A change
merged here reaches every such platform through the weekly template sync (a workflow that copies
shared files into them), so prefer additive, backward-compatible changes and keep placeholders
(`example.com`, `admin@example.com`, `<INSTANCE_AGE_PUBLIC_KEY>`) in place of real values.

> **If you run a platform created from this template:** this file is yours to replace with your own
> process. It is listed in [`.templatesyncignore`](.templatesyncignore), so the sync leaves your
> version alone, but a platform created before the entry existed does not have it yet. Check that
> `CONTRIBUTING.md` is in **your** `.templatesyncignore` and commit it there before the next sync
> runs. If a sync pull request is already open, restore your guide and commit the entry before you
> merge it; the entry does not undo a change that is already proposed.

Never put credentials, real domains, private platform details or an undisclosed vulnerability in a
public issue or pull request. Report a vulnerability through the private advisory form that
[`SECURITY.md`](SECURITY.md) describes.

## Make a first change

You need Git, [KSail](https://github.com/devantler-tech/ksail), `kubectl`,
[Mike Farah's yq v4](https://mikefarah.gitbook.io/yq/) and `jq`, plus network access: the renders
download pinned public charts and policies. No cluster, Docker engine, cloud account, GitHub App or
secret is needed, and none of the commands below contacts a cluster.

Fork `devantler-tech/platform-template` on GitHub, replace `YOUR-LOGIN` with your login, and work
from your fork:

```bash
git clone https://github.com/YOUR-LOGIN/platform-template.git
cd platform-template
git switch -c docs/first-contribution
```

Make a small wording improvement in `README.md`. A documentation-only change needs just
`git diff --check`, but run the full set once from the repository root as a rehearsal; these are the
checks any manifest change needs:

```bash
ksail --config ksail.yaml workload validate
GHCR_TOKEN=placeholder ksail --config ksail.prod.yaml workload validate
./scripts/validate-shared-cluster-policies.sh
./scripts/validate-shared-auto-vpa-policy.sh
./scripts/validate-recommended-labels-option.sh
git diff --check
```

Every command must exit 0. Each `ksail` run takes a few minutes, prints one `✔ … validated` line
per directory and file, then a line such as `✔ 255 files validated` (the number changes with the scaffold), possibly
followed by `⚠` warning lines. The two scripts each end with a `✓` line, and `git diff --check`
prints nothing. `GHCR_TOKEN` is a dummy value that lets a field in `ksail.prod.yaml` expand; nothing
is pushed anywhere.

`⚠` lines are warnings, not failures. `skipped Helm render` means a chart could not be downloaded
(no network, or no registry access), so that release was checked as written and not rendered.
`Kyverno policy warning … not evaluable offline` means a rule needs a live namespace to decide.
`Kyverno policy warning … failed (audit)` means a manifest breaks one of the template's own policies:
fix the manifest, or exempt it in the policy and say why.

Without KSail you can still confirm that both cluster entry points build, which catches a broken
reference but not a schema error:

```bash
kubectl kustomize k8s/clusters/local/ > /dev/null
kubectl kustomize k8s/clusters/prod/ > /dev/null
```

## Which checks a change needs

| You changed                                                                            | Run                                                                                                  |
|----------------------------------------------------------------------------------------|------------------------------------------------------------------------------------------------------|
| Anything under `k8s/`, `talos*/`, or a `ksail*.yaml` file                              | The five commands above                                                                              |
| The observability stack (Coroot, audit-log-forwarder, the cluster heartbeat)           | `./scripts/validate-observability-option.sh`                                                         |
| A HelmRelease or Flux Kustomization in a new namespace, or the production Flux `Alert` | `./scripts/validate-alert-coverage.sh` and `./scripts/tests/test-alert-coverage.sh`                  |
| Single sign-on hosts or routes (oauth2-proxy, Dex)                                     | `./scripts/tests/test-oauth2-proxy-sso-redirects.sh`                                                 |
| Cilium default-deny network policies                                                   | `./scripts/tests/test-default-deny-shape.sh`                                                         |
| `.github/workflows/bootstrap.yaml` or its documented inputs                            | `./scripts/validate-bootstrap-workflow.sh` (needs [actionlint](https://github.com/rhysd/actionlint)) |
| `AGENTS.md`, `CLAUDE.md` or `.claude/`                                                 | `./scripts/tests/test-instance-ai-rules.sh`                                                          |
| A manifest's file or directory name                                                    | The naming check in [`docs/VALIDATION.md`](docs/VALIDATION.md#manifest-naming) (needs Go)            |

Do not edit `*.enc.yaml` files or [`.sops.yaml`](.sops.yaml): they are encrypted placeholders that
the bootstrap replaces. [`AGENTS.md`](AGENTS.md) explains where a manifest change belongs (a shared
base or one cluster's overlay) and the naming rules.

## Maintaining the template

This section is for the AI agents that maintain `devantler-tech/platform-template`. It adds to
*Maintenance* in [`AGENTS.md`](AGENTS.md#maintenance), and wins where the two differ.

- Follow the shared rules in the
  [devantler-tech monorepo](https://github.com/devantler-tech/monorepo/blob/main/AGENTS.md). They say
  whom to trust, how an agent marks its work, and when it may merge a pull request.
- `AGENTS.md`, `CLAUDE.md` and `.claude/` are copied into every new platform. Keep them right for any
  owner, and put what applies only here into this section.
  `./scripts/tests/test-instance-ai-rules.sh` checks that.
- This repository is public, and a change reaches every platform made from it. Prefer additive,
  backward-compatible changes, and never commit a value that belongs to one platform.
- Fix shared files here and not in one platform. A file listed in `.templatesyncignore` is only a
  starting point that its owner changes, so keep it small and general.
- Never run a cluster here, and never run the branch of an outside contributor.
- Pin every GitHub Action to a full commit hash, our own included. `zizmor.yml` enforces it.

## What hosted CI runs

A pull request to this repository runs
[`validate-scaffold.yaml`](.github/workflows/validate-scaffold.yaml), which repeats the checks in
the table (all but the naming check) with a pinned KSail version. [`ci.yaml`](.github/workflows/ci.yaml) checks manifest names
when manifests change and scans the documentation for links to retired repositories, using the scope
in [`.github/retired-repo-links.json`](.github/retired-repo-links.json). That scan runs only here: a
platform created from the template owns its own scan scope and exceptions, and the sync leaves them
alone. On a first contribution from a fork, the workflows wait for a maintainer to approve the run.

Nothing here starts a cluster. The system test on a throwaway cluster and the production deployment
run only in a platform created from the template, where the needed secrets exist. A green pull
request here therefore shows that the scaffold renders and passes its contracts, not that it has
been deployed.

## Submit your change

Review the diff and stage only the paths you changed. For the README-only first change:

```bash
git add README.md
git commit -m "docs: clarify platform template onboarding"
git push -u origin docs/first-contribution
```

Signed commits are welcome but not required; GitHub's
[signing guide](https://docs.github.com/en/authentication/managing-commit-signature-verification/about-commit-signature-verification)
explains the setup.

Open a pull request to `devantler-tech/platform-template:main` using the inherited
[pull request template](https://github.com/devantler-tech/.github/blob/main/.github/PULL_REQUEST_TEMPLATE.md);
open it as a draft if it is not ready for review yet. Give it a
[Conventional Commit](https://www.conventionalcommits.org) title: it becomes the commit on `main`,
and platforms created from the template cut their releases from such commits. Say in plain language
what problem the change solves and for whom, link the issue for substantial work, and disclose AI
assistance when you used it. Pin any GitHub Action you add to a full commit hash. Required CI and a
review of the current head must pass before merge.

Follow the inherited
[code of conduct](https://github.com/devantler-tech/.github/blob/main/.github/CODE_OF_CONDUCT.md)
and keep the [license](LICENSE). Installing the GitHub App, running the Bootstrap workflow and
anything that needs a Hetzner or Cloudflare account are steps for someone running their own
platform, not for contributing here.
