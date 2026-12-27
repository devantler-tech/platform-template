---
name: maintain
description: Maintenance of this Kubernetes platform repository, such as updates, security and CI problems, faults in manifests, Helm charts or Flux, and small safe fixes. Static checks only; never runs a cluster. Use when asked to maintain this repository, or on a schedule.
---
# Platform maintenance

Follow **Maintenance** in [`AGENTS.md`](../../../AGENTS.md): whom to trust, how to make a change, and
what needs the owner's yes. Run the commands under *Validation* there before you open a draft pull
request. Never run a cluster for maintenance, and never run the branch of an outside contributor.
