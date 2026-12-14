def has_heartbeat_command:
  .command == ["/bin/sh", "-c"]
  and .args == [
    "url=\"$(cat /run/cluster-heartbeat/url)\" && printf \u0027url = \"%s\"\\n\u0027 \"$url\" | curl --config - -sf --max-time 10 --retry 3 --retry-delay 2 --retry-all-errors --retry-connrefused || true"
  ]
  and .env == null
  and .volumeMounts == [{name: "heartbeat-url", mountPath: "/run/cluster-heartbeat", readOnly: true}];
