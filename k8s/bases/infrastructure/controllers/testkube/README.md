# Testkube

A Kubernetes-native testing framework for testing Kubernetes applications.

- [Documentation](https://docs.testkube.io)
- [Helm Chart](https://github.com/kubeshop/helm-charts/tree/main/charts/testkube)

## Hand off the Testkube CRDs to Helm

Follow these steps on each existing Docker or customized instance where Flux applies the 13
[vendored Testkube CRDs](https://github.com/devantler-tech/platform-template/tree/7a6592f442c9d657a79083893e38c75e57cf64e9/k8s/bases/infrastructure/controllers/testkube/custom-resource-definitions).
The Testkube chart also installs them.
When a later sync removes the vendored copies, Flux can prune an unprotected CRD and Kubernetes
then deletes its custom resources, including tests, workflows, and execution history.
[Flux pruning documentation](https://fluxcd.io/flux/components/kustomize/kustomizations/#prune)

### 1. Reconcile prune protection

Take the signed [prune protection change (#365)](https://github.com/devantler-tech/platform-template/pull/365)
through your [instance template sync](../../../../../docs/BOOTSTRAP.md#2-release-the-to-do-scan-and-template-sync-use-the-token-broker)
and deploy it while all 13 vendored definitions are still present. If a sync bundles protection
and removal, take the protection patch in a separate instance PR and deploy it first. Wait for the
`infrastructure-controllers` Kustomization in `flux-system` to report `Ready` on the deployed
protection revision.

From the root of that instance checkout, run this in Bash with `kubectl`, `yq` v4 and `jq`.
Choose the instance's kubeconfig context and confirm the reported revision is the protection
revision with a `True` readiness status. The render is local, and the cluster commands only
read objects. Save the snapshot directory in private storage until the second stage.

```bash
set -euo pipefail
export LC_ALL=C
context='your-instance-context'
kubectl --context "$context" -n flux-system get \
  kustomizations.kustomize.toolkit.fluxcd.io infrastructure-controllers \
  -o jsonpath='{.status.lastAppliedRevision}{"\t"}{.status.conditions[?(@.type=="Ready")].status}{"\n"}'

snapshot_dir=$(mktemp -d)
printf 'Writing snapshots to %s\n' "$snapshot_dir"
vendored=k8s/bases/infrastructure/controllers/testkube/custom-resource-definitions

kubectl kustomize "$vendored" |
  yq -N -r 'select(.kind == "CustomResourceDefinition") | .metadata.name' |
  sort -u > "$snapshot_dir/names"
test "$(wc -l < "$snapshot_dir/names")" -eq 13

crds=()
while IFS= read -r name; do
  crds+=("$name")
done < "$snapshot_dir/names"

snapshot_testkube() {
  local stage=$1 crd
  kubectl --context "$context" get crd "${crds[@]}" -o json > "$snapshot_dir/$stage.crds.json"
  jq -er '.items[] | [.metadata.name, .metadata.uid] | @tsv' "$snapshot_dir/$stage.crds.json" |
    sort > "$snapshot_dir/$stage.crds.tsv"
  cut -f1 "$snapshot_dir/$stage.crds.tsv" | diff -u "$snapshot_dir/names" -

  for crd in "${crds[@]}"; do
    kubectl --context "$context" get "$crd" --all-namespaces -o json |
      jq -r --arg crd "$crd" '.items[] | [$crd, .metadata.namespace, .metadata.name, .metadata.uid] | @tsv'
  done > "$snapshot_dir/$stage.resources.tsv"
  sort -o "$snapshot_dir/$stage.resources.tsv" "$snapshot_dir/$stage.resources.tsv"
}

snapshot_testkube before
jq -e --arg key kustomize.toolkit.fluxcd.io/prune \
  'all(.items[]; .metadata.annotations[$key] == "disabled")' "$snapshot_dir/before.crds.json"
```

Proceed only when the commands succeed and the annotation check prints `true` for the set of 13.

### 2. Take the approved removal sync

Once every affected cluster passes the first stage, take the later sync that removes the vendored
copies and leaves the Testkube chart in place. Wait for Flux to reconcile that revision and for the
Testkube HelmRelease to be `Ready`, then compare with the saved snapshot in the same context.
In a new shell, set `context` and `snapshot_dir` to the saved values, then reuse the `crds` loop
and `snapshot_testkube` function from the first stage. Read names from the saved `names` file.

```bash
set -euo pipefail
export LC_ALL=C
snapshot_testkube after
diff -u "$snapshot_dir/before.crds.tsv" "$snapshot_dir/after.crds.tsv"
comm -23 "$snapshot_dir/before.resources.tsv" "$snapshot_dir/after.resources.tsv" \
  > "$snapshot_dir/missing.resources.tsv"
test ! -s "$snapshot_dir/missing.resources.tsv"
```

Success means all 13 CRD UIDs match and every recorded Testkube resource still has its original
UID. The last check allows new resources. If it fails, `missing.resources.tsv` lists the prior
objects to investigate.
