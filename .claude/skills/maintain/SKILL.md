---
name: maintain
description: Repository maintenance for the devantler-tech platform template — triage, dependency/security hygiene, CI health, manifest/Helm/Flux investigation, small confident fixes. Static validation only; never runs a cluster. Use when performing autonomous or on-request maintenance of this repo.
---
# Platform Template maintenance

Follow the **Maintenance** section of [`AGENTS.md`](../../../AGENTS.md) and its shared devantler-tech
conventions. Use static validation with `ksail --config ksail.yaml workload validate`,
`ksail --config ksail.prod.yaml workload validate`, or `kubectl kustomize`. Never run a cluster for
maintenance. Open draft PRs and apply the documented readiness conditions before marking them ready.
Never run an external contributor's branch locally.
