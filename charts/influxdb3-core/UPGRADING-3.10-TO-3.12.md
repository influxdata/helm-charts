# Upgrade InfluxDB 3 Core from 3.10.5 to 3.12.3

Chart 0.1.1 runs Core 3.10.5 by default; chart 0.2.0 runs Core 3.12.3.
This guide covers the direct upgrade and the intervening 3.11 configuration
changes. Core remains a single-node deployment.

## Before the first 3.12 startup

InfluxDB 3.12 commits a new catalog feature level on first startup of the single
Core node. Back up everything under the instance's `{prefix}/catalog/`,
including the catalog snapshot and logs under `catalog/v3/`, before that start.
Keep the backup and the previous chart, image tag, and values until you no longer
need rollback.

Stop Core while taking a consistent backup. Resolve the actual object-store
prefix from the deployment; `{prefix}` is a placeholder, not a literal directory.
Store the backup separately from the live catalog. For `file` storage, retaining
the PVC alone is not a pre-upgrade backup because the new process updates that
same data.

Do not edit the catalog manually.

## Review the 3.11 configuration changes

Existing Helm value keys remain supported. The chart preserves compatible
legacy environment names for a 3.10.5 image carried over through `image.tag` or
an older pod revision reading the updated ConfigMap.

- Review the [chart's size key aliases](README.md#configuration) and the
  [Core size syntax](https://docs.influxdata.com/influxdb3/core/reference/config-options/#size-option-values)
  before changing size settings.
- Keep `http.maxRequestSize` as a bare byte count while a 3.10.5 pod still uses
  the shared ConfigMap.
- `objectStorage.cacheEndpoint` never configured a functional cache. Since 3.11
  its environment variable is ignored and the old command flag is rejected.
- `dataLifecycle.hardDeleteDefaultDuration` has never affected server behavior.
  The server now warns when it is supplied; remove it from your values.
- Python package-management disabling and asynchronous-trigger concurrency
  limits are available through the new processing-engine keys on 3.11+.
- Startup probes now allow about 15 minutes for catalog loading and WAL replay.
  If you set a drain timeout, also give Kubernetes enough termination grace.

## Review the behavior changes

- The chart now correctly applies
  `security.auth.adminToken.recovery.httpBind`. Earlier chart versions ignored
  it. A non-loopback bind can expose unauthenticated admin-token recovery
  outside the pod. Any non-loopback bind requires
  `security.auth.adminToken.recovery.allowNonLoopback: true`. Remove `httpBind`
  to keep recovery disabled, or use a loopback address for local recovery.
- Review the [Core release notes](https://docs.influxdata.com/influxdb3/core/release-notes/)
  and the [3.12 upgrade changes](https://docs.influxdata.com/influxdb3/core/admin/upgrade/#other-changes-to-review-before-you-upgrade-to-312)
  when updating dashboards, alerts, and write-client retry settings.

## Upgrade the chart

Confirm that your catalog backup is complete, review your values, and make sure
an explicit `image.tag` does not retain 3.10.5 unintentionally.

```sh
helm upgrade core influxdata/influxdb3-core --version 0.2.0 -f my-values.yaml --set-string acknowledgeUpgrade=3.12
```

`acknowledgeUpgrade: "3.12"` confirms operator intent. It does not take a backup
or prove that migration has completed. Fresh installs require no acknowledgement.
A fresh Helm release that reuses old data still needs the pre-upgrade backup.
Subsequent Helm upgrades use the ConfigMap's recorded boundary. A recognized
3.10.5 image override does not claim to have applied 3.12.

Custom image tags cannot be inferred from the chart version: an unknown target
requires explicit acknowledgement on upgrade, and the chart does not invent a
3.12 marker for it. Use `helm upgrade --dry-run=server` to exercise the checks
against live release metadata. Client-side upgrade previews need the explicit
acknowledgement when they cannot read the marker. Template-only GitOps renderers
must enforce this operational step outside Helm.

Verify that the Core pod starts, its actual image is 3.12.3, and existing data,
writes, queries, authentication, and any configured plugins still work.

## Roll back to the previous chart and Core 3.10.5

1. Stop the 3.12 process before restoring data.
2. Restore the complete pre-upgrade `{prefix}/catalog/` backup to its original
   location. Do not merge new catalog logs into the restored backup.
3. Reinstall the previous chart version and original image and values, then
   start Core 3.10.5 and verify the data.

A plain Helm rollback changes Kubernetes resources but does not restore the
catalog. This procedure does not assume how a 3.10.5 binary would handle a
catalog modified by 3.12. Writes accepted after the backup may be lost on
rollback.

## References

- [Core upgrade guide](https://docs.influxdata.com/influxdb3/core/admin/upgrade/)
- [Core release notes](https://docs.influxdata.com/influxdb3/core/release-notes/)
- [Core configuration and 3.11 renames](https://docs.influxdata.com/influxdb3/core/reference/config-options/)
