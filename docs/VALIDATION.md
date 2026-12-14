# Validation

What the static checks listed in [AGENTS.md](../AGENTS.md#validation) prove, the opt-in cluster paths
and their checks, and the manifest naming rules.

## Policy gates

The policy gates render both provider payloads. The shared-policy gate verifies
that the default remote Helm remediation policy remains pinned to its reviewed
revision and retains its expected mutation contract. The workload-sizing gate
verifies that sizing comes only from the pinned catalog `auto-vpa` GeneratingPolicy
form and never from the classic ClusterPolicy next to it. The recommended-label gate
proves the separate opt-in profiles preserve default absence and the reviewed
label-mutation contract. The drain-safety gate holds the pinned catalog
`validate-pdb-drain-safe` policy, its consumer exception and the replica floor
and ceiling to Audit-only, and fails on any template-owned PodDisruptionBudget
that sets `minAvailable` (use `maxUnavailable: 1`, which never deadlocks a drain).

## Opt-in cluster paths

Coroot is the observability stack on the default cluster paths. The earlier
`clusters/local-coroot` and `clusters/prod-coroot` opt-in paths remain as aliases that
render exactly the defaults. Validate the defaults, the aliases and the stack's contract
with:

```bash
./scripts/validate-observability-option.sh
```

Recommended workload labels are also default-off. The selectable
`clusters/local-recommended-labels` and `clusters/prod-recommended-labels` paths
import the immutable shared policy through provider profiles. Validate the
default absence, opt-in renders, and exact policy contract with the
`validate-recommended-labels-option.sh` command in [AGENTS.md](../AGENTS.md#validation).

## Manifest naming

Manifest naming follows the reference platform's conventions (platform#2315),
enforced by the shared `devantler-tech/.github/actions/validate-naming` action (a CI gate
on manifest, naming-configuration, and naming-workflow changes):

- **Kebab-case** directories and file stems everywhere under `k8s/` and `talos*/`
  (vendored upstream files inside CR folders — e.g. the testkube CRD dumps —
  keep their upstream names).
- **One Kubernetes resource per file** (vendored upstream operator bundles exempt).
- **Filenames lead with the kebab-cased Kind**: `<kind>.yaml` or
  `<kind>-<purpose>.yaml` (e.g. `cilium-network-policy.yaml`, `http-route.yaml`,
  `config-map-corefile.yaml`).
- **Flux Kustomization CRs** live in `flux-kustomization-<purpose>.yaml`; kustomize
  build files are always `kustomization.yaml`.
- **CR folders** (a folder grouping instances of one non-workload Kind) are named
  the Kind's kebab-case plural (`cluster-security-exceptions/`, `external-secrets/`)
  and their files are named by intent, not Kind — the folder already says the Kind.
  New plural-Kind folders are registered in the configuration's `cr-directories` list.
- **Patch fragments** live under a `patches/` directory, named by intent as
  `<verb>-<purpose>.yaml` (`store-data-on-hcloud.yaml`) — never a redundant
  `-patch` suffix and never led by the patched Kind.
- **Talos machine-config patches** (`talos*/`) hold one YAML document per file,
  named by intent (`encrypt-state-partition.yaml`, `allow-apid-ingress.yaml`).
- **Instance-owned bootstrap variable files keep their `variables-*` names** —
  they match `.templatesyncignore` patterns, and renaming them would make
  template-sync overwrite an instance's tailored values with template defaults
  (the gate carries an explicit exemption list for them).

Shared defaults live in [`.github/manifest-naming.yaml`](../.github/manifest-naming.yaml)
and are template-owned. An instance that needs different roots or exceptions
copies that file to `.github/manifest-naming.local.yaml`, edits the copy, and
commits it. CI uses the override when present. The template never ships that
override, and `.templatesyncignore` protects it, so syncs update shared defaults
without overwriting an instance's tailored configuration. `patch-roots: ["talos*"]`
continues to cover new machine-config environments automatically.

Run the same pinned gate locally before a manifest PR, with Go installed:

```bash
actions_dir="$(mktemp -d)"
git clone --quiet --depth 1 --branch v7.2.11 https://github.com/devantler-tech/.github.git "$actions_dir"
git -C "$actions_dir" checkout --quiet --detach ef34177c48310d4e8d6605233cb7218b926dcc55
GOWORK=off go -C "$actions_dir/actions/validate-naming" run -mod=readonly . \
  --root "$PWD" --config .github/manifest-naming.yaml
```

Pass `.github/manifest-naming.local.yaml` instead when using an instance override.
Go setup and dependency downloads need network access; validation itself is
offline and never contacts a cluster.

## Vendored manifests

After refreshing the CDI or KubeVirt operator bundles or the Testkube CRDs,
run `./scripts/normalize-vendored-manifests.sh` with `yq` and `npx` available.
It applies the pinned YAML formatter and corrects known upstream typos in CRD
descriptions. It compares all other resource data before writing the output.
