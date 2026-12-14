def cluster_policies($name):
  [.[] | select(
    type == "object"
    and .apiVersion == "kyverno.io/v1"
    and .kind == "ClusterPolicy"
    and .metadata.name == $name
  )];
