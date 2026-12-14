#!/usr/bin/env bash
set -euo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$repo_root"
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT

controllers=k8s/bases/infrastructure/controllers
manifests=(
  "$controllers/cdi/cdi-operator.yaml"
  "$controllers/kubevirt/kubevirt-operator.yaml"
  "$controllers/testkube/custom-resource-definitions/"*.io_*.yaml
)
schema_descriptions='select(.kind == "CustomResourceDefinition") |
  .spec.versions[].schema.openAPIV3Schema |
  .. | select(tag == "!!map" and has("description")) | .description'
without_descriptions="del($schema_descriptions) | sort_keys(..)"

formatted=()
for manifest in "${manifests[@]}"; do
  output="$scratch/$manifest"
  mkdir -p "$(dirname "$output")"
  sed -E \
    -e 's/shoud /should /g' \
    -e 's/continer /container /g' \
    -e 's/: v?1alphav1$/: v1alpha1/g' \
    -e 's/BatchShutdownInteral interval/batch eviction interval/g' \
    -e 's/TestWorkfloStepwStatus has/TestWorkflowStepStatus has/g' \
    -e 's/^((  )*) When ServiceMonitorNamespace is set/\1When ServiceMonitorNamespace is set/' \
    "$manifest" >"$output"
  if [[ $(head -n 1 "$output") != '---' ]]; then
    {
      printf '%s\n' '---'
      cat "$output"
    } >"$output.with-marker"
    mv "$output.with-marker" "$output"
  fi
  formatted+=("$output")
done
npx --yes prettier@3.9.10 --write "${formatted[@]}"

for manifest in "${manifests[@]}"; do
  yq -o=json -I=0 "$without_descriptions" "$manifest" >"$scratch/before.json"
  yq -o=json -I=0 "$without_descriptions" "$scratch/$manifest" >"$scratch/after.json"
  if ! cmp -s "$scratch/before.json" "$scratch/after.json"; then
    printf 'Normalization altered resource data in %s\n' "$manifest" >&2
    exit 1
  fi
done
for manifest in "${manifests[@]}"; do
  if ! cmp -s "$manifest" "$scratch/$manifest"; then
    cp "$scratch/$manifest" "$manifest"
  fi
done
