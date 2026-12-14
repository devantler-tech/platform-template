def has_heartbeat_command:
  .command == ["/bin/sh", "-c"]
  and .args == [
    "printf \u0027url = \"%s\"\\n\u0027 \"$HEARTBEAT_URL\" | curl --config - -sf --max-time 10 --retry 3 --retry-delay 2 --retry-all-errors --retry-connrefused || true"
  ]
  and .env == [{name: "HEARTBEAT_URL", valueFrom: {secretKeyRef: {name: "cluster-heartbeat", key: "url"}}}];
