{{/*
Expand the name of the chart.
*/}}
{{- define "influxdb3-enterprise.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
*/}}
{{- define "influxdb3-enterprise.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Main configuration ConfigMap name.
*/}}
{{- define "influxdb3-enterprise.configMapName" -}}
{{- printf "%s-config" (include "influxdb3-enterprise.fullname" .) }}
{{- end }}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "influxdb3-enterprise.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "influxdb3-enterprise.labels" -}}
helm.sh/chart: {{ include "influxdb3-enterprise.chart" . }}
{{ include "influxdb3-enterprise.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "influxdb3-enterprise.selectorLabels" -}}
app.kubernetes.io/name: {{ include "influxdb3-enterprise.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Service account name
*/}}
{{- define "influxdb3-enterprise.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "influxdb3-enterprise.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{/*
Object storage secret name
*/}}
{{- define "influxdb3-enterprise.objectStorageSecretName" -}}
{{- $type := .Values.objectStorage.type | default "s3" -}}
{{- $defaultSecret := printf "%s-object-storage" (include "influxdb3-enterprise.fullname" .) -}}
{{- if eq $type "s3" -}}
{{- $s3 := .Values.objectStorage.s3 | default dict -}}
{{- get $s3 "existingSecret" | default $defaultSecret -}}
{{- else if eq $type "azure" -}}
{{- $azure := .Values.objectStorage.azure | default dict -}}
{{- get $azure "existingSecret" | default $defaultSecret -}}
{{- else if eq $type "google" -}}
{{- $google := .Values.objectStorage.google | default dict -}}
{{- get $google "existingSecret" | default $defaultSecret -}}
{{- else -}}
{{- $defaultSecret -}}
{{- end -}}
{{- end }}

{{/*
License secret name
*/}}
{{- define "influxdb3-enterprise.licenseSecretName" -}}
{{- if .Values.license.existingSecret }}
{{- .Values.license.existingSecret }}
{{- else }}
{{- include "influxdb3-enterprise.fullname" . }}-license
{{- end }}
{{- end }}

{{/*
Minimum recognizable source version supported by this chart's upgrade path.
When a future chart requires a newer source release, advance this full version,
the intermediate chart, and the version it provides in the validation error.
*/}}
{{- define "influxdb3-enterprise.minimumUpgradeSource" -}}
3.11.3
{{- end }}

{{/*
Reject a known unsupported upgrade source. This inspects configured StatefulSet
state only. The ingester is used because every supported deployment has one and
all components share the chart-level product image. Operators must still verify
the versions of every running node.
*/}}
{{- define "influxdb3-enterprise.validateUpgradeSourceVersion" -}}
{{- if .Release.IsUpgrade -}}
{{- $name := printf "%s-ingester" (include "influxdb3-enterprise.fullname" .) -}}
{{- $statefulSet := lookup "apps/v1" "StatefulSet" .Release.Namespace $name | default dict -}}
{{- $containers := dig "spec" "template" "spec" "containers" (list) $statefulSet -}}
{{- $image := "" -}}
{{- range $container := $containers -}}
{{- if eq (get $container "name") "influxdb3" -}}
{{- $image = get $container "image" | default "" -}}
{{- end -}}
{{- end -}}
{{- if and $image (not (contains "@" $image)) -}}
{{- $imageName := last (splitList "/" $image) -}}
{{- if contains ":" $imageName -}}
{{- $tag := last (splitList ":" $imageName) -}}
{{- $version := include "influxdb3-enterprise.releaseTagVersion" $tag -}}
{{- $minimum := include "influxdb3-enterprise.minimumUpgradeSource" . -}}
{{- if and $version (semverCompare (printf "<%s" $minimum) $version) -}}
{{- fail (printf "The ingester StatefulSet is configured for InfluxDB %s. Upgrade this release to InfluxDB %s or later (chart 0.15.0 provides 3.11.5), verify every node runs the upgraded version, then upgrade to this chart." $version $minimum) -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end }}

{{/*
Require acknowledgement of the InfluxDB 3.10 catalog migration.
*/}}
{{- define "influxdb3-enterprise.validateCatalogMigrationAcknowledgement" -}}
{{- if and .Release.IsUpgrade (ne (toString .Values.acknowledgeCatalogMigration) "true") -}}
{{- $name := include "influxdb3-enterprise.configMapName" . -}}
{{- $configMap := lookup "v1" "ConfigMap" .Release.Namespace $name -}}
{{- $annotations := dict -}}
{{- if $configMap -}}
{{- $annotations = $configMap.metadata.annotations | default dict -}}
{{- end -}}
{{- if ne (get $annotations "influxdata.com/catalog-format") "v3" -}}
{{- fail (printf "Could not verify influxdata.com/catalog-format=v3 on ConfigMap %q. Follow UPGRADING-3.9-TO-3.10.md, then set acknowledgeCatalogMigration: true for the one-time upgrade or client-side preview." $name) -}}
{{- end -}}
{{- end -}}
{{- end }}

{{/*
Latest automatic upgrade boundary recognized by this chart.
Advance only for a new automatic compatibility transition, not each product release.
*/}}
{{- define "influxdb3-enterprise.upgradeBoundary" -}}
3.12
{{- end }}

{{/*
Require acknowledgement when an upgrade targets an unapplied upgrade boundary.
The recorded boundary is chart configuration history, not server state.
*/}}
{{- define "influxdb3-enterprise.validateUpgradeBoundaryAcknowledgement" -}}
{{- $boundary := include "influxdb3-enterprise.upgradeBoundary" . -}}
{{- $boundaryVersion := printf "%s.0" $boundary -}}
{{- $acknowledgement := get .Values "acknowledgeUpgrade" -}}
{{- if kindIs "invalid" $acknowledgement -}}
{{- $acknowledgement = "" -}}
{{- end -}}
{{- if not (kindIs "string" $acknowledgement) -}}
{{- fail "acknowledgeUpgrade must be a quoted string such as \"3.12\"." -}}
{{- end -}}
{{- if and (ne $acknowledgement "") (not (regexMatch "^[0-9]+\\.[0-9]+$" $acknowledgement)) -}}
{{- fail "acknowledgeUpgrade must be empty or use X.Y form such as \"3.12\"." -}}
{{- end -}}
{{- $name := include "influxdb3-enterprise.configMapName" . -}}
{{- $configMap := lookup "v1" "ConfigMap" .Release.Namespace $name | default dict -}}
{{- $recorded := dig "metadata" "annotations" "influxdata.com/upgrade-boundary-applied" "" $configMap -}}
{{- if and $recorded (not (regexMatch "^[0-9]+\\.[0-9]+$" $recorded)) -}}
{{- fail (printf "influxdata.com/upgrade-boundary-applied on ConfigMap %q must use X.Y form; got %q." $name $recorded) -}}
{{- end -}}
{{- $targetVersion := include "influxdb3-enterprise.targetProductVersion" . -}}
{{- $requiresBoundary := semverCompare (printf ">=%s-0" $boundaryVersion) $targetVersion -}}
{{- $alreadyApplied := false -}}
{{- if $recorded -}}
{{- $alreadyApplied = semverCompare (printf ">=%s" $boundaryVersion) (printf "%s.0" $recorded) -}}
{{- end -}}
{{- if and .Release.IsUpgrade $requiresBoundary (not $alreadyApplied) (ne $acknowledgement $boundary) -}}
{{- fail (printf "Could not verify influxdata.com/upgrade-boundary-applied>=%s on ConfigMap %q. Verify that every node runs 3.11.3 or later and follow UPGRADING-3.11-TO-3.12.md, then set acknowledgeUpgrade: %q for the one-time upgrade or client-side preview." $boundary $name $boundary) -}}
{{- end -}}
{{- end }}

{{/*
Validate object storage type
*/}}
{{- define "influxdb3-enterprise.validateObjectStorageType" -}}
{{- $type := default "s3" .Values.objectStorage.type -}}
{{- $valid := list "s3" "azure" "google" "file" -}}
{{- if not (has $type $valid) -}}
{{- fail (printf "Invalid objectStorage.type: %s. Must be one of: %s" $type (join ", " $valid)) -}}
{{- end -}}
{{- end }}

{{/*
Validate license type
*/}}
{{- define "influxdb3-enterprise.validateLicenseType" -}}
{{- $type := default "trial" .Values.license.type -}}
{{- $valid := list "trial" "commercial" -}}
{{- if not (has $type $valid) -}}
{{- fail (printf "Invalid license.type: %s. Must be one of: %s" $type (join ", " $valid)) -}}
{{- end -}}
{{- end }}

{{/*
Validate Azure object storage auth config
*/}}
{{- define "influxdb3-enterprise.validateAzureObjectStorageAuth" -}}
{{- if eq .Values.objectStorage.type "azure" -}}
{{- $azure := .Values.objectStorage.azure | default dict -}}
{{- $existingSecret := get $azure "existingSecret" | default "" -}}
{{- $storageAccount := get $azure "storageAccount" | default "" -}}
{{- $accessKey := get $azure "accessKey" | default "" -}}
{{- if not $existingSecret -}}
{{- if not (and $storageAccount $accessKey) -}}
{{- fail "When objectStorage.type=azure and objectStorage.azure.existingSecret is not set, both objectStorage.azure.storageAccount and objectStorage.azure.accessKey must be set." -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end }}

{{/*
Validate S3 object storage auth config
*/}}
{{- define "influxdb3-enterprise.validateS3ObjectStorageAuth" -}}
{{- if eq .Values.objectStorage.type "s3" -}}
{{- $s3 := .Values.objectStorage.s3 | default dict -}}
{{- $existingSecret := get $s3 "existingSecret" | default "" -}}
{{- $accessKeyID := get $s3 "accessKeyId" | default "" -}}
{{- $secretAccessKey := get $s3 "secretAccessKey" | default "" -}}
{{- $sessionToken := get $s3 "sessionToken" | default "" -}}
{{- if and (not $existingSecret) (or (and $accessKeyID (not $secretAccessKey)) (and (not $accessKeyID) $secretAccessKey)) -}}
{{- fail "When objectStorage.type=s3, objectStorage.s3.accessKeyId and objectStorage.s3.secretAccessKey must be set together." -}}
{{- end -}}
{{- if and (not $existingSecret) $sessionToken (not (and $accessKeyID $secretAccessKey)) -}}
{{- fail "When objectStorage.type=s3 and objectStorage.s3.sessionToken is set, both objectStorage.s3.accessKeyId and objectStorage.s3.secretAccessKey must also be set." -}}
{{- end -}}
{{- end -}}
{{- end }}

{{/*
Validate Google object storage auth config
*/}}
{{- define "influxdb3-enterprise.validateGoogleObjectStorageAuth" -}}
{{- if eq .Values.objectStorage.type "google" -}}
{{- $google := .Values.objectStorage.google | default dict -}}
{{- $existingSecret := get $google "existingSecret" | default "" -}}
{{- $serviceAccountJSON := get $google "serviceAccountJson" | default "" -}}
{{- if not (or $existingSecret $serviceAccountJSON) -}}
{{- fail "When objectStorage.type=google, set either objectStorage.google.existingSecret or objectStorage.google.serviceAccountJson." -}}
{{- end -}}
{{- end -}}
{{- end }}

{{/*
Validate object store TLS CA config
*/}}
{{- define "influxdb3-enterprise.validateObjectStoreTlsCa" -}}
{{- $tlsCa := .Values.objectStorage.tlsCa | default dict -}}
{{- $certPath := get $tlsCa "certPath" | default "" -}}
{{- $existingSecret := get $tlsCa "existingSecret" | default "" -}}
{{- if and $certPath $existingSecret -}}
{{- fail "Set only one of objectStorage.tlsCa.certPath or objectStorage.tlsCa.existingSecret." -}}
{{- end -}}
{{- end }}

{{/*
Validate admin token bootstrap config
*/}}
{{- define "influxdb3-enterprise.validateAdminTokenConfig" -}}
{{- $security := .Values.security | default dict -}}
{{- $auth := get $security "auth" | default dict -}}
{{- $adminToken := get $auth "adminToken" | default dict -}}
{{- $existingSecret := get $adminToken "existingSecret" | default "" -}}
{{- $adminTokenFile := get $adminToken "file" | default "" -}}
{{- if and $existingSecret $adminTokenFile -}}
{{- fail "Set only one of security.auth.adminToken.existingSecret or security.auth.adminToken.file." -}}
{{- end -}}
{{- $recovery := get $adminToken "recovery" | default dict -}}
{{- if and (hasKey $recovery "allowNonLoopback") (not (kindIs "bool" (get $recovery "allowNonLoopback"))) -}}
{{- fail "security.auth.adminToken.recovery.allowNonLoopback must be a boolean (true or false)." -}}
{{- end -}}
{{- end }}

{{/*
Validate permission tokens bootstrap config
*/}}
{{- define "influxdb3-enterprise.validatePermissionTokensConfig" -}}
{{- $security := .Values.security | default dict -}}
{{- $auth := get $security "auth" | default dict -}}
{{- $permissionTokens := get $auth "permissionTokens" | default dict -}}
{{- $existingSecret := get $permissionTokens "existingSecret" | default "" -}}
{{- $permissionTokensFile := get $permissionTokens "file" | default "" -}}
{{- if and $existingSecret $permissionTokensFile -}}
{{- fail "Set only one of security.auth.permissionTokens.existingSecret or security.auth.permissionTokens.file." -}}
{{- end -}}
{{- end }}

{{/*
License checksum (handles existingSecret via lookup)
*/}}
{{- define "influxdb3-enterprise.licenseChecksum" -}}
{{- if .Values.license.existingSecret -}}
{{- $secret := (lookup "v1" "Secret" .Release.Namespace .Values.license.existingSecret) -}}
{{- if $secret -}}{{ toYaml $secret.data | sha256sum }}{{- else -}}""{{- end -}}
{{- else -}}
{{ include (print $.Template.BasePath "/secret-license.yaml") . | sha256sum }}
{{- end -}}
{{- end }}

{{/*
TLS secret name
*/}}
{{- define "influxdb3-enterprise.tlsSecretName" -}}
{{- if .Values.security.tls.existingSecret }}
{{- .Values.security.tls.existingSecret }}
{{- else }}
{{- include "influxdb3-enterprise.fullname" . }}-tls
{{- end }}
{{- end }}

{{- define "influxdb3-enterprise.objectStoreSecretEnv" -}}
{{- $objectStoreSecretName := include "influxdb3-enterprise.objectStorageSecretName" . }}
{{- if eq .Values.objectStorage.type "s3" }}
  {{- $s3 := .Values.objectStorage.s3 | default dict }}
  {{- $s3ExistingSecret := get $s3 "existingSecret" | default "" }}
  {{- $s3AccessKeyID := get $s3 "accessKeyId" | default "" }}
  {{- $s3SecretAccessKey := get $s3 "secretAccessKey" | default "" }}
  {{- if or $s3ExistingSecret (and $s3AccessKeyID $s3SecretAccessKey) }}
- name: AWS_ACCESS_KEY_ID
  valueFrom:
    secretKeyRef:
      name: {{ $objectStoreSecretName }}
      key: access-key-id
- name: AWS_SECRET_ACCESS_KEY
  valueFrom:
    secretKeyRef:
      name: {{ $objectStoreSecretName }}
      key: secret-access-key
- name: AWS_SESSION_TOKEN
  valueFrom:
    secretKeyRef:
      name: {{ $objectStoreSecretName }}
      key: session-token
      optional: true
  {{- end }}
{{- else if eq .Values.objectStorage.type "azure" }}
  {{- $azure := .Values.objectStorage.azure | default dict }}
  {{- $azureExistingSecret := get $azure "existingSecret" | default "" }}
  {{- $azureStorageAccount := get $azure "storageAccount" | default "" }}
  {{- $azureAccessKey := get $azure "accessKey" | default "" }}
  {{- if $azureExistingSecret }}
- name: AZURE_STORAGE_ACCOUNT
  valueFrom:
    secretKeyRef:
      name: {{ $objectStoreSecretName }}
      key: storage-account
- name: AZURE_STORAGE_ACCESS_KEY
  valueFrom:
    secretKeyRef:
      name: {{ $objectStoreSecretName }}
      key: access-key
  {{- else if $azureStorageAccount }}
- name: AZURE_STORAGE_ACCOUNT
  value: {{ $azureStorageAccount | quote }}
  {{- if $azureAccessKey }}
- name: AZURE_STORAGE_ACCESS_KEY
  valueFrom:
    secretKeyRef:
      name: {{ $objectStoreSecretName }}
      key: access-key
  {{- end }}
  {{- end }}
{{- end }}
{{- end }}

{{/*
License environment (shared across components)
*/}}
{{- define "influxdb3-enterprise.licenseEnv" -}}
{{- if or .Values.license.existingSecret (or .Values.license.email .Values.license.file) }}
{{- $licenseType := .Values.license.type | default "trial" -}}
{{- if and (eq $licenseType "trial") (or .Values.license.email .Values.license.existingSecret) }}
- name: INFLUXDB3_LICENSE_EMAIL
  valueFrom:
    secretKeyRef:
      name: {{ include "influxdb3-enterprise.licenseSecretName" . }}
      key: license-email
{{- end }}
{{- if .Values.license.file }}
- name: INFLUXDB3_LICENSE_FILE
  value: "/etc/influxdb/license"
{{- else if and .Values.license.existingSecret (eq $licenseType "commercial") }}
- name: INFLUXDB3_LICENSE_FILE
  value: "/etc/influxdb/license"
{{- end }}
- name: INFLUXDB3_LICENSE_TYPE
  value: {{ $licenseType | quote }}
{{- end }}
{{- end }}

{{/*
Preconfigured admin token environment
*/}}
{{- define "influxdb3-enterprise.adminTokenEnv" -}}
{{- $security := .Values.security | default dict -}}
{{- $auth := get $security "auth" | default dict -}}
{{- $adminToken := get $auth "adminToken" | default dict -}}
{{- $adminTokenFile := get $adminToken "file" | default "" -}}
{{- if get $adminToken "existingSecret" }}
- name: INFLUXDB3_ADMIN_TOKEN_FILE
  value: "/etc/influxdb/admin-token/admin-token.json"
{{- else if $adminTokenFile }}
- name: INFLUXDB3_ADMIN_TOKEN_FILE
  value: {{ $adminTokenFile | quote }}
{{- end }}
{{- end }}

{{/*
Preconfigured permission tokens environment
*/}}
{{- define "influxdb3-enterprise.permissionTokensEnv" -}}
{{- $security := .Values.security | default dict -}}
{{- $auth := get $security "auth" | default dict -}}
{{- $permissionTokens := get $auth "permissionTokens" | default dict -}}
{{- $permissionTokensFile := get $permissionTokens "file" | default "" -}}
{{- if get $permissionTokens "existingSecret" }}
- name: INFLUXDB3_PERMISSION_TOKENS_FILE
  value: "/etc/influxdb/permission-tokens/permission-tokens.json"
{{- else if $permissionTokensFile }}
- name: INFLUXDB3_PERMISSION_TOKENS_FILE
  value: {{ $permissionTokensFile | quote }}
{{- end }}
{{- end }}

{{/*
Pod name environment for stable StatefulSet node IDs
*/}}
{{- define "influxdb3-enterprise.podNameEnv" -}}
- name: POD_NAME
  valueFrom:
    fieldRef:
      fieldPath: metadata.name
{{- end }}

{{/*
Global plus component-specific extra environment variables.
Component-specific entries override global entries with the same name.
*/}}
{{- define "influxdb3-enterprise.componentExtraEnv" -}}
{{- $global := .root.Values.extraEnv | default (list) -}}
{{- $component := .component.extraEnv | default (list) -}}
{{- $componentNames := dict -}}
{{- range $env := $component }}
{{- with $env.name }}
{{- $_ := set $componentNames . true -}}
{{- end }}
{{- end }}
{{- /* The component's logs block. Precedence, lowest first: global extraEnv, these, the
     component's extraEnv - so a filter already set through extraEnv keeps winning, and a name
     is emitted once. Only the INFLUXDB3_ name counts as set: the official images since 3.10
     carry ENV INFLUXDB3_LOG_FILTER=info, which beats a legacy LOG_FILTER on the server, so
     deferring to that spelling would leave the image default. */}}
{{- $logs := .component.logs | default dict -}}
{{- $logsEnv := list -}}
{{- range $mapping := list
  (list "logFilter" "INFLUXDB3_LOG_FILTER")
  (list "logFormat" "INFLUXDB3_LOG_FORMAT")
  (list "logDestination" "INFLUXDB3_LOG_DESTINATION") }}
{{- $name := index $mapping 1 -}}
{{- $value := get $logs (index $mapping 0) -}}
{{- if and (not (kindIs "invalid" $value)) (ne (toString $value) "") (not (hasKey $componentNames $name)) }}
{{- $logsEnv = append $logsEnv (dict "name" $name "value" (toString $value)) -}}
{{- $_ := set $componentNames $name true -}}
{{- end }}
{{- end }}
{{- $overrides := dict -}}
{{- range $env := concat $global $component -}}
{{- with $env.name -}}{{- $_ := set $overrides . true -}}{{- end -}}
{{- end -}}
{{- $authEnv := list -}}
{{- range $env := include "influxdb3-enterprise.userAuthEnv" (dict "root" .root "componentName" (.componentName | default "") "overrides" $overrides) | fromYamlArray -}}
{{- if not (hasKey $overrides $env.name) -}}
{{- $authEnv = append $authEnv $env -}}
{{- end -}}
{{- end -}}
{{- $extraEnv := list -}}
{{- range $env := $global }}
{{- $name := $env.name | default "" -}}
{{- if or (not $name) (not (hasKey $componentNames $name)) }}
{{- $extraEnv = append $extraEnv $env -}}
{{- end }}
{{- end }}
{{- $extraEnv = deepCopy (concat $authEnv $extraEnv $logsEnv $component) -}}
{{- range $env := $extraEnv -}}
{{- if has (kindOf $env.value) (list "bool" "int" "int64" "float64") -}}
{{- $_ := set $env "value" (include "influxdb3-enterprise.plainInteger" $env.value) -}}
{{- end -}}
{{- end -}}
{{- if $extraEnv }}
{{- toYaml $extraEnv }}
{{- end }}
{{- end }}

{{/*
Air-gap protection for non-processor pods. If the user explicitly sets
INFLUXDB3_UNSET_VARS through extraEnv, that value is authoritative.
Docs:
https://docs.influxdata.com/influxdb3/enterprise/reference/config-options/#disable-the-processing-engine
*/}}
{{- define "influxdb3-enterprise.nonProcessorUnsetVars" -}}
{{- $global := .root.Values.extraEnv | default (list) -}}
{{- $component := .component.extraEnv | default (list) -}}
{{- $userSet := false -}}
{{- range (concat $global $component) -}}
{{- if eq (.name | default "") "INFLUXDB3_UNSET_VARS" -}}
{{- $userSet = true -}}
{{- end -}}
{{- end -}}
{{- if not $userSet }}
- name: INFLUXDB3_UNSET_VARS
  value: "INFLUXDB3_PLUGIN_DIR"
{{- end -}}
{{- end }}

{{/*
PachaTree environment variables shared by storage roles.
*/}}
{{- define "influxdb3-enterprise.pachaTreeEnv" -}}
{{- $engine := .Values.engine | default dict -}}
{{- $pachaTree := get $engine "pachaTree" | default dict -}}
{{- range $mapping := list
  (list "enginePathPrefix" "INFLUXDB3_ENGINE_PATH_PREFIX")
  (list "maxTotalColumns" "INFLUXDB3_MAX_TOTAL_COLUMNS")
  (list "enableRetention" "INFLUXDB3_ENABLE_RETENTION")
  (list "disableHybridQuery" "INFLUXDB3_DISABLE_HYBRID_QUERY")
  (list "enableAutoDvc" "INFLUXDB3_ENABLE_AUTO_DVC")
  (list "autoDvcMaxCardinality" "INFLUXDB3_AUTO_DVC_MAX_CARDINALITY")
  (list "autoDvcRefreshInterval" "INFLUXDB3_AUTO_DVC_REFRESH_INTERVAL")
  (list "upgradePollInterval" "INFLUXDB3_UPGRADE_POLL_INTERVAL")
  (list "fileCacheEvictAfter" "INFLUXDB3_FILE_CACHE_EVICT_AFTER")
  (list "walFlushConcurrency" "INFLUXDB3_WAL_FLUSH_CONCURRENCY")
  (list "walBufferSize" "INFLUXDB3_WAL_BUFFER_SIZE")
  (list "walSnapshotsToKeep" "INFLUXDB3_WAL_SNAPSHOTS_TO_KEEP")
  (list "snapshotSize" "INFLUXDB3_SNAPSHOT_SIZE")
  (list "snapshotDuration" "INFLUXDB3_SNAPSHOT_DURATION")
  (list "maxConcurrentSnapshots" "INFLUXDB3_MAX_CONCURRENT_SNAPSHOTS")
  (list "mergeThresholdSize" "INFLUXDB3_MERGE_THRESHOLD_SIZE")
  (list "gen0MaxRowsPerFile" "INFLUXDB3_GEN0_MAX_ROWS_PER_FILE")
  (list "gen0MaxFileSize" "INFLUXDB3_GEN0_MAX_FILE_SIZE")
  (list "walReplicaRecoveryConcurrency" "INFLUXDB3_WAL_REPLICA_RECOVERY_CONCURRENCY")
  (list "walReplicaSteadyConcurrency" "INFLUXDB3_WAL_REPLICA_STEADY_CONCURRENCY")
  (list "walReplicaQueueLength" "INFLUXDB3_WAL_REPLICA_QUEUE_LENGTH")
  (list "walReplicaRecoveryTailSkipLimit" "INFLUXDB3_WAL_REPLICA_RECOVERY_TAIL_SKIP_LIMIT")
  (list "replicaGen0LoadConcurrency" "INFLUXDB3_REPLICA_SNAPSHOT_MANIFEST_LOAD_CONCURRENCY")
  (list "replicaMaxBufferSize" "INFLUXDB3_REPLICA_MAX_BUFFER_SIZE")
  (list "shardCount" "INFLUXDB3_SHARD_COUNT")
  (list "compactorInputSizeBudget" "INFLUXDB3_COMPACTOR_INPUT_SIZE_BUDGET")
  (list "finalCompactionAge" "INFLUXDB3_FINAL_COMPACTION_AGE")
  (list "compactorCleanupCooldown" "INFLUXDB3_COMPACTOR_CLEANUP_COOLDOWN")
  (list "l1TailTargetSize" "INFLUXDB3_L1_TAIL_TARGET_SIZE")
  (list "l1TargetFileSize" "INFLUXDB3_L1_TARGET_FILE_SIZE")
  (list "l1PromotionCount" "INFLUXDB3_L1_PROMOTION_COUNT")
  (list "l2TailTargetSize" "INFLUXDB3_L2_TAIL_TARGET_SIZE")
  (list "l2TargetFileSize" "INFLUXDB3_L2_TARGET_FILE_SIZE")
  (list "l2PromotionCount" "INFLUXDB3_L2_PROMOTION_COUNT")
  (list "l3TailTargetSize" "INFLUXDB3_L3_TAIL_TARGET_SIZE")
  (list "l3TargetFileSize" "INFLUXDB3_L3_TARGET_FILE_SIZE")
  (list "l3PromotionCount" "INFLUXDB3_L3_PROMOTION_COUNT")
  (list "l4TailTargetSize" "INFLUXDB3_L4_TAIL_TARGET_SIZE")
  (list "l4TargetFileSize" "INFLUXDB3_L4_TARGET_FILE_SIZE")
}}
{{- $key := index $mapping 0 -}}
{{- if and (hasKey $pachaTree $key) (not (kindIs "invalid" (get $pachaTree $key))) }}
{{- $value := get $pachaTree $key }}
- name: {{ index $mapping 1 }}
{{- if eq $key "enginePathPrefix" }}
{{- /* Preserve the existing storage prefix's string representation. */}}
  value: {{ $value | quote }}
{{- else }}
  value: {{ include "influxdb3-enterprise.quote" $value }}
{{- end }}
{{- end }}
{{- end }}
{{- end }}

{{/* Return the enabled components whose endpoint is known to require credentials. */}}
{{- define "influxdb3-enterprise.componentsRequiringEndpointAuth" -}}
{{- $version := include "influxdb3-enterprise.targetProductVersion" .root -}}
{{- if semverCompare ">=3.11.0" $version -}}
{{- $auth := .root.Values.security.auth -}}
{{- $global := .root.Values.extraEnv | default list -}}
{{- $protected := list -}}
{{- range $name := list "ingester" "querier" "compactor" "processingEngine" "webui" -}}
{{- $component := get $.root.Values $name | default dict -}}
{{- if $component.enabled -}}
{{- $env := dict -}}
{{- if $auth.disabled -}}
{{- $_ := set $env "INFLUXDB3_WITHOUT_AUTH" (dict "value" "true") -}}
{{- $_ := set $env "INFLUXDB3_START_WITHOUT_AUTH" (dict "value" "true") -}}
{{- end -}}
{{- if $auth.disableAuthz -}}
{{- $_ := set $env "INFLUXDB3_DISABLE_AUTHZ" (dict "value" (join "," $auth.disableAuthz)) -}}
{{- end -}}
{{- range $entry := concat $global ($component.extraEnv | default list) -}}
{{- with $entry.name -}}{{- $_ := set $env . $entry -}}{{- end -}}
{{- end -}}
{{/* The image entrypoint unsets variables before starting the server. */}}
{{- $unsetVarsKnown := true -}}
{{- with get $env "INFLUXDB3_UNSET_VARS" -}}
{{- $unsetVars := get . "value" | toString -}}
{{- $unsetVarsKnown = and (not .valueFrom) (not (contains "$(" $unsetVars)) -}}
{{- range regexFindAll `\S+` $unsetVars -1 -}}
{{- $_ := unset $env . -}}
{{- end -}}
{{- end -}}
{{- $withoutAuth := or (get $env "INFLUXDB3_WITHOUT_AUTH") (get $env "INFLUXDB3_START_WITHOUT_AUTH") -}}
{{- $authRequired := true -}}
{{- if $withoutAuth -}}
{{- $authRequired = and (not $withoutAuth.valueFrom) (eq (get $withoutAuth "value" | toString) "false") -}}
{{- end -}}
{{- if and $authRequired $unsetVarsKnown -}}
{{- $exemptions := "" -}}
{{- $known := true -}}
{{- with get $env "INFLUXDB3_DISABLE_AUTHZ" -}}
{{- $exemptions = get . "value" | toString -}}
{{- $known = and (not .valueFrom) (not (contains "$(" $exemptions)) -}}
{{- end -}}
{{- $exempt := false -}}
{{- range splitList "," $exemptions -}}
{{- $exempt = or $exempt (eq (trim .) $.endpoint) -}}
{{- end -}}
{{- if and $known (not $exempt) -}}
{{- $protected = append $protected $name -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- join ", " $protected -}}
{{- end -}}
{{- end }}

{{- define "influxdb3-enterprise.validateProbeAuth" -}}
{{- if .Values.probes.enabled -}}
{{- with include "influxdb3-enterprise.componentsRequiringEndpointAuth" (dict "root" . "endpoint" "health") -}}
{{- fail (printf "probes.enabled=true requires unauthenticated access to /health for %s. Check security.auth.disableAuthz and extraEnv auth overrides." .) -}}
{{- end -}}
{{- end -}}
{{- end }}

{{/*
Probe configuration (shared across components)
*/}}
{{- define "influxdb3-enterprise.probes" -}}
{{- if .Values.probes.enabled }}
livenessProbe:
  httpGet:
    path: /health
    port: http
    {{- if .Values.security.tls.enabled }}
    scheme: HTTPS
    {{- end }}
  initialDelaySeconds: {{ .Values.probes.liveness.initialDelaySeconds }}
  periodSeconds: {{ .Values.probes.liveness.periodSeconds }}
  timeoutSeconds: {{ .Values.probes.liveness.timeoutSeconds }}
  failureThreshold: {{ .Values.probes.liveness.failureThreshold }}
readinessProbe:
  httpGet:
    path: /health
    port: http
    {{- if .Values.security.tls.enabled }}
    scheme: HTTPS
    {{- end }}
  initialDelaySeconds: {{ .Values.probes.readiness.initialDelaySeconds }}
  periodSeconds: {{ .Values.probes.readiness.periodSeconds }}
  timeoutSeconds: {{ .Values.probes.readiness.timeoutSeconds }}
  failureThreshold: {{ .Values.probes.readiness.failureThreshold }}
startupProbe:
  httpGet:
    path: /health
    port: http
    {{- if .Values.security.tls.enabled }}
    scheme: HTTPS
    {{- end }}
  initialDelaySeconds: {{ .Values.probes.startup.initialDelaySeconds }}
  periodSeconds: {{ .Values.probes.startup.periodSeconds }}
  timeoutSeconds: {{ .Values.probes.startup.timeoutSeconds }}
  failureThreshold: {{ .Values.probes.startup.failureThreshold }}
{{- end }}
{{- end }}

{{/*
Effective image tag.
*/}}
{{- define "influxdb3-enterprise.imageTag" -}}
{{- .Values.image.tag | default (printf "%s-enterprise" .Chart.AppVersion) }}
{{- end }}

{{/* Return the product version of a recognized Enterprise release tag, or empty. */}}
{{- define "influxdb3-enterprise.releaseTagVersion" -}}
{{- $recognizedTag := regexFind `^v?[0-9]+\.[0-9]+\.[0-9]+-enterprise(-[A-Za-z0-9._-]+)?$` . -}}
{{- $recognizedTag | splitList "-enterprise" | first | trimPrefix "v" -}}
{{- end }}

{{/*
Resolve the required product version from the image tag or image.productVersion.
A suffix after -enterprise denotes a packaging revision of the official binary.
*/}}
{{- define "influxdb3-enterprise.targetProductVersion" -}}
{{- $tag := include "influxdb3-enterprise.imageTag" . -}}
{{- $releaseTag := regexReplaceAll `@sha256:[0-9a-f]{64}$` $tag "" -}}
{{- $tagVersion := include "influxdb3-enterprise.releaseTagVersion" $releaseTag -}}
{{- $declaredVersion := get .Values.image "productVersion" -}}
{{- if kindIs "invalid" $declaredVersion -}}
{{- $declaredVersion = "" -}}
{{- end -}}
{{- if not (kindIs "string" $declaredVersion) -}}
{{- fail "image.productVersion must be a quoted string such as \"3.12.3\"." -}}
{{- end -}}
{{- if and $declaredVersion (not (regexMatch `^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$` $declaredVersion)) -}}
{{- fail "image.productVersion must be empty or use X.Y.Z form such as \"3.12.3\"." -}}
{{- end -}}
{{- if and $tagVersion $declaredVersion (ne $tagVersion $declaredVersion) -}}
{{- fail (printf "image.productVersion %q does not match version %q from the effective image tag." $declaredVersion $tagVersion) -}}
{{- end -}}
{{- if not (or $tagVersion $declaredVersion) -}}
{{- fail (printf "image.tag %q does not identify an InfluxDB 3 Enterprise version. Set image.productVersion to the version in the image, such as \"3.12.3\"." $tag) -}}
{{- end -}}
{{- $tagVersion | default $declaredVersion -}}
{{- end }}

{{/*
Image reference
*/}}
{{- define "influxdb3-enterprise.image" -}}
{{- $registry := .Values.image.registry }}
{{- $repository := .Values.image.repository }}
{{- printf "%s/%s:%s" $registry $repository (include "influxdb3-enterprise.imageTag" .) }}
{{- end }}

{{/*
Ingester internode gRPC port.
The fallback supports upgrades using --reuse-values from releases that predate
ingester.internode.port.
*/}}
{{- define "influxdb3-enterprise.ingesterInternodePort" -}}
{{- $ingester := .Values.ingester | default dict -}}
{{- $internode := get $ingester "internode" | default dict -}}
{{- get $internode "port" | default 8183 -}}
{{- end }}

{{/*
Ingester Pod name shared by the StatefulSet, per-pod Service, and test.
*/}}
{{- define "influxdb3-enterprise.ingesterPodName" -}}
{{- printf "%s-ingester-%d" (include "influxdb3-enterprise.fullname" .root) (int .ordinal) -}}
{{- end }}

{{/*
Querier internode gRPC port used by Explorer. The fallback supports --reuse-values
from releases that predate querier.internode.port.
*/}}
{{- define "influxdb3-enterprise.querierInternodePort" -}}
{{- $querier := .Values.querier | default dict -}}
{{- $internode := get $querier "internode" | default dict -}}
{{- get $internode "port" | default 8183 -}}
{{- end }}

{{/*
Querier Pod name shared by the StatefulSet and per-pod Service.
*/}}
{{- define "influxdb3-enterprise.querierPodName" -}}
{{- printf "%s-querier-%d" (include "influxdb3-enterprise.fullname" .root) (int .ordinal) -}}
{{- end }}

{{/*
Compactor internode gRPC port. The fallback supports --reuse-values from
releases that predate distributed compaction support.
*/}}
{{- define "influxdb3-enterprise.compactorInternodePort" -}}
{{- $internode := get .Values.compactor "internode" | default dict -}}
{{- get $internode "port" | default 8183 -}}
{{- end }}

{{/*
Compactor Pod name shared by the StatefulSet and per-pod Service.
*/}}
{{- define "influxdb3-enterprise.compactorPodName" -}}
{{- printf "%s-compactor-%d" (include "influxdb3-enterprise.fullname" .root) (int .ordinal) -}}
{{- end }}

{{/*
Shared volume mounts (license/TLS/GCS and user extras)
*/}}
{{- define "influxdb3-enterprise.sharedVolumeMounts" -}}
{{- if eq .Values.objectStorage.type "file" }}
- name: object-storage
  mountPath: {{ .Values.objectStorage.file.dataDir }}
{{- end }}
{{- if eq .Values.objectStorage.type "google" }}
- name: google-service-account
  mountPath: /var/secrets/google
  readOnly: true
{{- end }}
{{- $s3 := .Values.objectStorage.s3 | default dict }}
{{- if and (eq .Values.objectStorage.type "s3") (get $s3 "credentialsFile") }}
- name: aws-credentials
  mountPath: /etc/influxdb/aws
  readOnly: true
{{- end }}
{{- $licenseType := .Values.license.type | default "trial" -}}
{{- if .Values.license.file }}
- name: license
  mountPath: /etc/influxdb/license
  subPath: license
  readOnly: true
{{- else if and .Values.license.existingSecret (eq $licenseType "commercial") }}
- name: license
  mountPath: /etc/influxdb/license
  subPath: license
  readOnly: true
{{- end }}
{{- if .Values.security.tls.enabled }}
- name: tls
  mountPath: /etc/influxdb/tls
  readOnly: true
{{- end }}
{{- $tlsCa := .Values.objectStorage.tlsCa | default dict }}
{{- if get $tlsCa "existingSecret" }}
- name: object-store-ca
  mountPath: /etc/influxdb/object-store-ca
  readOnly: true
{{- end }}
{{- with .Values.extraVolumeMounts }}
{{ toYaml . }}
{{- end }}
{{- end }}

{{/*
Admin token volume mounts
*/}}
{{- define "influxdb3-enterprise.adminTokenVolumeMounts" -}}
{{- $security := .Values.security | default dict -}}
{{- $auth := get $security "auth" | default dict -}}
{{- $adminToken := get $auth "adminToken" | default dict -}}
{{- if get $adminToken "existingSecret" }}
- name: admin-token
  mountPath: /etc/influxdb/admin-token
  readOnly: true
{{- end }}
{{- end }}

{{/*
Permission tokens volume mounts
*/}}
{{- define "influxdb3-enterprise.permissionTokensVolumeMounts" -}}
{{- $security := .Values.security | default dict -}}
{{- $auth := get $security "auth" | default dict -}}
{{- $permissionTokens := get $auth "permissionTokens" | default dict -}}
{{- if get $permissionTokens "existingSecret" }}
- name: permission-tokens
  mountPath: /etc/influxdb/permission-tokens
  readOnly: true
{{- end }}
{{- end }}

{{/*
Processor plugin volume mounts (chart-managed or existing plugins PVC, or shared mounts)
*/}}
{{- define "influxdb3-enterprise.processorPluginVolumeMounts" -}}
{{- $pluginsPVCEnabled := true -}}
{{- if hasKey . "pluginsPVCEnabled" -}}
{{- $pluginsPVCEnabled = (get . "pluginsPVCEnabled") -}}
{{- end -}}
{{- $pluginDir := .pluginDir | default "/plugins" -}}
{{- $root := .root -}}
{{- if $pluginsPVCEnabled }}
- name: plugins
  mountPath: {{ $pluginDir }}
{{- end }}
{{ include "influxdb3-enterprise.sharedVolumeMounts" $root }}
{{- end }}

{{/*
Whether processor plugin volume mounts are present
*/}}
{{- define "influxdb3-enterprise.hasProcessorPluginVolumeMounts" -}}
{{- $mounts := include "influxdb3-enterprise.processorPluginVolumeMounts" . | trim -}}
{{- ternary "true" "false" (ne $mounts "") -}}
{{- end }}

{{/*
Shared volumes (license/TLS/GCS and user extras)
*/}}
{{- define "influxdb3-enterprise.sharedVolumes" -}}
{{- if eq .Values.objectStorage.type "file" }}
- name: object-storage
  persistentVolumeClaim:
    claimName: {{ include "influxdb3-enterprise.fullname" . }}-object-storage
{{- end }}
{{- if eq .Values.objectStorage.type "google" }}
- name: google-service-account
  secret:
    secretName: {{ include "influxdb3-enterprise.objectStorageSecretName" . }}
    items:
      - key: service-account.json
        path: service-account.json
{{- end }}
{{- $s3 := .Values.objectStorage.s3 | default dict }}
{{- if and (eq .Values.objectStorage.type "s3") (get $s3 "credentialsFile") }}
- name: aws-credentials
  secret:
    secretName: {{ include "influxdb3-enterprise.fullname" . }}-aws-credentials
    items:
      - key: credentials
        path: credentials
{{- end }}
{{- $licenseType := .Values.license.type | default "trial" -}}
{{- if .Values.license.file }}
- name: license
  secret:
    secretName: {{ include "influxdb3-enterprise.licenseSecretName" . }}
    optional: true
    items:
      - key: license-file
        path: license
{{- else if and .Values.license.existingSecret (eq $licenseType "commercial") }}
- name: license
  secret:
    secretName: {{ include "influxdb3-enterprise.licenseSecretName" . }}
    optional: true
    items:
      - key: license-file
        path: license
{{- end }}
{{- if .Values.security.tls.enabled }}
- name: tls
  secret:
    secretName: {{ include "influxdb3-enterprise.tlsSecretName" . }}
{{- end }}
{{- $tlsCa := .Values.objectStorage.tlsCa | default dict }}
{{- if get $tlsCa "existingSecret" }}
- name: object-store-ca
  secret:
    secretName: {{ get $tlsCa "existingSecret" }}
    items:
      - key: ca.crt
        path: ca.crt
{{- end }}
{{- with .Values.extraVolumes }}
{{ toYaml . }}
{{- end }}
{{- end }}

{{/*
Admin token volumes
*/}}
{{- define "influxdb3-enterprise.adminTokenVolumes" -}}
{{- $security := .Values.security | default dict -}}
{{- $auth := get $security "auth" | default dict -}}
{{- $adminToken := get $auth "adminToken" | default dict -}}
{{- if get $adminToken "existingSecret" }}
- name: admin-token
  secret:
    secretName: {{ get $adminToken "existingSecret" }}
    items:
      - key: admin-token.json
        path: admin-token.json
{{- end }}
{{- end }}

{{/*
Permission tokens volumes
*/}}
{{- define "influxdb3-enterprise.permissionTokensVolumes" -}}
{{- $security := .Values.security | default dict -}}
{{- $auth := get $security "auth" | default dict -}}
{{- $permissionTokens := get $auth "permissionTokens" | default dict -}}
{{- if get $permissionTokens "existingSecret" }}
- name: permission-tokens
  secret:
    secretName: {{ get $permissionTokens "existingSecret" }}
    items:
      - key: permission-tokens.json
        path: permission-tokens.json
{{- end }}
{{- end }}

{{/*
Termination grace period for the ingester, querier, compactor and processor pods.

Returns the value as a plain decimal integer, or an empty string when the key is
absent or null so the Kubernetes default of 30s still applies. Leading zeros are
dropped because the field is rendered unquoted and YAML reads 0031 as octal 25.
*/}}
{{- define "influxdb3-enterprise.terminationGracePeriodValue" -}}
{{- $v := index (.Values.shutdown | default dict) "terminationGracePeriodSeconds" -}}
{{- if ne $v nil -}}
{{- regexReplaceAll "^0+([0-9])" (include "influxdb3-enterprise.plainInteger" $v | trim) "${1}" -}}
{{- end -}}
{{- end }}

{{/* Return the shutdown duration in milliseconds, or an empty string if it cannot be parsed. */}}
{{- define "influxdb3-enterprise.shutdownTimeoutMillis" -}}
{{- $raw := . | toString | trim -}}
{{/* humantime's units, longest spelling first so regexFindAll does not stop at m in ms. */}}
{{- $unit := "nanos|nsec|ns|usec|us|µs|millis|msec|ms|seconds|second|secs|sec|s|minutes|minute|mins|min|months|month|m|hours|hour|hrs|hr|h|days|day|d|weeks|week|wks|wk|w|M|years|year|yrs|yr|y" -}}
{{- $number := "[0-9]{1,18}(\\.[0-9]{1,19})?" -}}
{{- if eq $raw "0" -}}
0
{{- else if regexMatch (printf "^(%s *(%s) *)+$" $number $unit) $raw -}}
{{- $drainMs := 0.0 -}}
{{- range $part := regexFindAll (printf "%s *(%s)" $number $unit) $raw -1 -}}
{{- $n := regexFind (printf "^%s" $number) $part | float64 -}}
{{- $u := regexReplaceAll (printf "^%s *" $number) $part "" -}}
{{- $mult := 31557600000 -}}
{{- if has $u (list "nanos" "nsec" "ns") -}}{{- $mult = 0.000001 -}}
{{- else if has $u (list "usec" "us" "µs") -}}{{- $mult = 0.001 -}}
{{- else if has $u (list "millis" "msec" "ms") -}}{{- $mult = 1 -}}
{{- else if has $u (list "seconds" "second" "secs" "sec" "s") -}}{{- $mult = 1000 -}}
{{- else if has $u (list "minutes" "minute" "mins" "min" "m") -}}{{- $mult = 60000 -}}
{{- else if has $u (list "hours" "hour" "hrs" "hr" "h") -}}{{- $mult = 3600000 -}}
{{- else if has $u (list "days" "day" "d") -}}{{- $mult = 86400000 -}}
{{- else if has $u (list "weeks" "week" "wks" "wk" "w") -}}{{- $mult = 604800000 -}}
{{- else if has $u (list "months" "month" "M") -}}{{- $mult = 2630016000 -}}
{{- end -}}
{{- $drainMs = addf $drainMs (mulf $n $mult) -}}
{{- end -}}
{{- $drainMs -}}
{{- end -}}
{{- end }}

{{/*
Reject a grace period that ends before the drain does.

A configured terminationGracePeriodSeconds triggers the check. The chart passes
shutdown.timeout through and compares it using humantime's units, including
fractions. The check is a lower bound because the server finishes its background
shutdown before the drain starts.
*/}}
{{- define "influxdb3-enterprise.validateShutdownConfig" -}}
{{- $shutdown := .Values.shutdown | default dict -}}
{{- if ne (index $shutdown "terminationGracePeriodSeconds") nil -}}
{{- $grace := include "influxdb3-enterprise.terminationGracePeriodValue" . -}}
{{/* kubelet holds the grace period as nanoseconds in an int64, which ends near 9.2e9 seconds. */}}
{{- if not (regexMatch "^(0|[1-9][0-9]{0,8})$" $grace) -}}
{{- fail (printf "shutdown.terminationGracePeriodSeconds must be a whole number of seconds from 0 to 999999999, got %q." $grace) -}}
{{- end -}}
{{- $graceMs := mul ($grace | atoi) 1000 -}}
{{- $timeout := index $shutdown "timeout" -}}
{{- if ne $timeout nil -}}
{{- $raw := $timeout | toString | trim -}}
{{- $duration := include "influxdb3-enterprise.shutdownTimeoutMillis" $raw -}}
{{- if not $duration -}}
{{- fail (printf "shutdown.timeout (%s) cannot be compared with shutdown.terminationGracePeriodSeconds. Write it as a duration such as 1.5s or 1h 30m, or remove terminationGracePeriodSeconds." $raw) -}}
{{- end -}}
{{- $drainMs := $duration | float64 -}}
{{/* A zero timeout skips the drain, so there is nothing to outlast. */}}
{{- if and (gt $drainMs 0.0) (le (float64 $graceMs) $drainMs) -}}
{{- fail (printf "shutdown.terminationGracePeriodSeconds (%s) is not longer than shutdown.timeout (%s), so kubelet sends SIGKILL before the drain finishes. The server also finishes its background shutdown before the drain starts, so leave a margin beyond the timeout." $grace $raw) -}}
{{- end -}}
{{- else if lt $graceMs 30000 -}}
{{- fail (printf "shutdown.terminationGracePeriodSeconds (%s) is shorter than the server's default drain of 30s, so kubelet sends SIGKILL before the drain can finish. Raise it to at least 30, or set a shorter shutdown.timeout." $grace) -}}
{{- end -}}
{{- end -}}
{{- end }}

{{/*
Check the per-component logs blocks: known keys, string values, and the value sets the
server accepts for format and destination (closed and identical since 3.9, matched
case-insensitively as the server does).

logFilter is rejected for whitespace, which the server never reads as written: a directive
is [target][=level] with no room for a space, so tracing-subscriber either fails to parse
it and panics, or folds it into the target name and the directive matches nothing. A filter
using the [span] form may legally contain spaces inside the brackets, so there the check
narrows to the ends and the commas.

The top-level logs block is left alone: it has shipped since 0.10.0, and a value that is
wrong in the same way renders there today, so a check on it would refuse an upgrade that
works now.
*/}}
{{- define "influxdb3-enterprise.validateComponentLogs" -}}
{{- $kinds := dict "float64" "number" "int64" "number" "bool" "boolean" "slice" "list" "map" "map" -}}
{{- $allowed := dict "logFormat" (list "full" "pretty" "json" "logfmt") "logDestination" (list "stdout" "stderr") -}}
{{- $keys := list "logFilter" "logFormat" "logDestination" -}}
{{- range $scope := list "ingester" "querier" "compactor" "processingEngine" -}}
{{- $component := get $.Values $scope | default dict -}}
{{- $path := printf "%s.logs" $scope -}}
{{- if and (hasKey $component "logs") (not (kindIs "invalid" (get $component "logs"))) -}}
{{- $logs := get $component "logs" -}}
{{- if not (kindIs "map" $logs) -}}
{{- fail (printf "%s must be a map with %s, got %s." $path (join ", " $keys) (get $kinds (kindOf $logs) | default "string")) -}}
{{- end -}}
{{- range $key, $value := $logs -}}
{{- if not (has $key $keys) -}}
{{- fail (printf "%s.%s is not a per-component log key; %s takes %s. queryLogSize stays in the top-level logs block." $path $key $path (join ", " $keys)) -}}
{{- end -}}
{{- if not (kindIs "invalid" $value) -}}
{{- if not (kindIs "string" $value) -}}
{{- fail (printf "%s.%s must be a string, got %s. YAML reads off, on, yes and no as booleans, so quote the value: \"off\"." $path $key (get $kinds (kindOf $value) | default "string")) -}}
{{- end -}}
{{- if eq $key "logFilter" -}}
{{- /* \s is ASCII only, so name the Unicode separators the server's trim() also folds. */ -}}
{{- $ws := "[\\s\\x{0b}\\x{85}\\p{Zs}]" -}}
{{- $pattern := ternary (printf "^%s|%s$|%s,|,%s" $ws $ws $ws $ws) $ws (contains "[" $value) -}}
{{- if regexMatch $pattern $value -}}
{{- fail (printf "%s.logFilter has whitespace the server cannot read, got %q; a directive is target=level with no space in it, so the server panics on the filter or folds the space into a target name that matches nothing. Remove the whitespace." $path $value) -}}
{{- end -}}
{{- end -}}
{{- if and (hasKey $allowed $key) (ne $value "") (not (has (lower $value) (get $allowed $key))) -}}
{{- fail (printf "%s.%s must be one of %s, got %q." $path $key (join ", " (get $allowed $key)) $value) -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end }}

{{/*
Quote a value for the server's environment with a whole number written out in digits, since quote
alone writes 1000000 from a values file as "1e+06". Values file numbers are float64, so digits
beyond 2^53 are already rounded when the chart sees them. A null renders nothing, as quote does.
*/}}
{{- define "influxdb3-enterprise.quote" -}}
{{- if not (kindIs "invalid" .) -}}
{{- include "influxdb3-enterprise.plainInteger" . | quote -}}
{{- end -}}
{{- end }}

{{/*
Render a user-supplied annotations map with every value as a string. The API server rejects
a number or a boolean as an annotation value, and toYaml keeps one from a values file as is.
*/}}
{{- define "influxdb3-enterprise.annotations" -}}
{{- $annotations := dict }}
{{- range $key, $value := . }}
{{- $_ := set $annotations $key (include "influxdb3-enterprise.plainInteger" $value) }}
{{- end }}
{{- toYaml $annotations }}
{{- end }}

{{/*
Render a number from a values file as a plain decimal string. Such a number is a float64,
and toString prints 1000000 as 1e+06, which clap rejects for a usize.
A null value renders as an empty string.
*/}}
{{- define "influxdb3-enterprise.plainInteger" -}}
{{- if not (kindIs "invalid" .) -}}
{{- if and (kindIs "float64" .) (eq (floor .) .) -}}
{{- printf "%.0f" . -}}
{{- else -}}
{{- toString . -}}
{{- end -}}
{{- end -}}
{{- end }}
Reject a memory size the server will not take.

InfluxDB accepts b, kb, mb, gb and tb - all binary, 1024-based - or a whole
percentage, with optional whitespace before the suffix. Bare numbers were
rejected in 3.11 because they used to mean megabytes, and Kubernetes suffixes
such as Gi are not in the server's table at all, so both reach the container and
crash-loop it. The deprecated aliases keep the old lenient parsing and are not
checked.

Whether the configured sizes add up to more than the container can hold is the
server's call, not the chart's: it sums them only for query-only nodes, using
its own set of reservations, and warns rather than refusing to start. See the
Memory Budget section of the README.
*/}}
{{- define "influxdb3-enterprise.validateMemorySize" -}}
{{- $key := .key -}}
{{- $raw := .value | toString | trim | lower -}}
{{/* Quote the value as the user wrote it. toString on a values-file number goes through %v,
     which switches to exponent form above six digits, so integral floats are printed whole. */}}
{{- $shown := .value | toString -}}
{{- if and (kindIs "float64" .value) (eq (floor .value) .value) -}}
{{- $shown = printf "%.0f" .value -}}
{{- end -}}
{{- $allowPercent := true -}}
{{- if hasKey . "allowPercent" -}}
{{- if not (kindIs "bool" .allowPercent) -}}
{{- fail (printf "internal error: allowPercent for %s must be a bool, got %q." $key ($allowPercent | toString)) -}}
{{- end -}}
{{- $allowPercent = .allowPercent -}}
{{- end -}}
{{/* Spell out what the server takes, since the two size types differ only on percentages. */}}
{{- $units := "a unit suffix the server accepts (b, kb, mb, gb, tb - all 1024-based)" -}}
{{- if eq $raw "" -}}
{{- fail (printf "%s is set to an empty value. Remove the key to use the server default, or give it %s." $key $units) -}}
{{- end -}}
{{- if hasSuffix "%" $raw -}}
{{- if not $allowPercent -}}
{{- fail (printf "%s is an absolute file size and does not take a percentage, got %q. Use %s." $key $shown $units) -}}
{{- end -}}
{{- $pct := trimSuffix "%" $raw | trim | trimPrefix "+" -}}
{{- if not (regexMatch "^[0-9]+$" $pct) -}}
{{- fail (printf "%s must be a whole percentage such as \"20%%\", got %q." $key $shown) -}}
{{- end -}}
{{/* Sprig int64 reads a leading zero as octal (0120 is 80) and returns 0 for a bad digit or an
     overflow, so drop the zeros - the server ignores them - and bound the length before converting. */}}
{{- $pct = regexReplaceAll "^0+([0-9])" $pct "${1}" -}}
{{- if or (gt (len $pct) 3) (gt ($pct | int64) 100) -}}
{{- fail (printf "%s must be between 0 and 100 percent, got %q." $key $shown) -}}
{{- end -}}
{{- else if not (regexMatch "^\\+?[0-9]+\\s*(kb|mb|gb|tb|b)$" $raw) -}}
{{- if $allowPercent -}}
{{- fail (printf "%s must carry %s or be a percentage, got %q. Bare numbers and Kubernetes suffixes such as Gi are rejected by InfluxDB and the pod will not start." $key $units $shown) -}}
{{- else -}}
{{- fail (printf "%s must carry %s, got %q. It is an absolute file size, so a percentage is not accepted either, and bare numbers and Kubernetes suffixes such as Gi are rejected by InfluxDB." $key $units $shown) -}}
{{- end -}}
{{- end -}}
{{- end }}

{{/*
Check every memory size a release sets, whatever its limits look like.

Only keys the release actually sets are checked, and a key cleared with null is
left alone. Gating on truthiness instead would skip 0 and false, which are the
values that reach the pod and stop it starting.
*/}}
{{- define "influxdb3-enterprise.validateMemorySizeKey" -}}
{{- $src := .src -}}
{{- $name := .name -}}
{{- if and (hasKey $src $name) (not (kindIs "invalid" (get $src $name))) -}}
{{- $args := dict "key" .key "value" (get $src $name) -}}
{{- if hasKey . "allowPercent" -}}
{{- $args = merge $args (dict "allowPercent" .allowPercent) -}}
{{- end -}}
{{- include "influxdb3-enterprise.validateMemorySize" $args -}}
{{- end -}}
{{- end }}

{{- define "influxdb3-enterprise.validateMemorySizes" -}}
{{- $caching := .Values.caching | default dict -}}
{{- include "influxdb3-enterprise.validateMemorySizeKey" (dict "src" $caching "name" "fileCacheSize" "key" "caching.fileCacheSize") -}}
{{- range $name := list "ingester" "querier" "compactor" "processingEngine" -}}
{{- $memory := get (get $.Values $name | default dict) "memory" | default dict -}}
{{- include "influxdb3-enterprise.validateMemorySizeKey" (dict "src" $memory "name" "execMemPoolSize" "key" (printf "%s.memory.execMemPoolSize" $name)) -}}
{{- include "influxdb3-enterprise.validateMemorySizeKey" (dict "src" $memory "name" "forceSnapshotMemSize" "key" (printf "%s.memory.forceSnapshotMemSize" $name)) -}}
{{- end -}}
{{- $pacha := get (get .Values "engine" | default dict) "pachaTree" | default dict -}}
{{- range $k := list "replicaMaxBufferSize" "walBufferSize" "snapshotSize" "mergeThresholdSize" "compactorInputSizeBudget" "l1TailTargetSize" "l1TargetFileSize" "l2TailTargetSize" "l2TargetFileSize" "l3TailTargetSize" "l3TargetFileSize" "l4TailTargetSize" "l4TargetFileSize" -}}
{{- include "influxdb3-enterprise.validateMemorySizeKey" (dict "src" $pacha "name" $k "key" (printf "engine.pachaTree.%s" $k)) -}}
{{- end -}}
{{/* gen0MaxFileSize is a ByteSize: the server takes a unit there but not a percentage. */}}
{{- include "influxdb3-enterprise.validateMemorySizeKey" (dict "src" $pacha "name" "gen0MaxFileSize" "key" "engine.pachaTree.gen0MaxFileSize" "allowPercent" false) -}}
{{- end }}

{{/*
Check the Web UI block. The session secret is what the server signs UI sessions with; it
refuses to start in webui mode without one, and every Web UI pod in the cluster has to
share the same value or a session breaks as soon as it lands on another pod.
*/}}
{{- define "influxdb3-enterprise.validateWebui" -}}
{{- $webui := .Values.webui | default dict -}}
{{- if $webui.enabled -}}
{{- $secret := ($webui.sessionSecret | default dict).existingSecret | default "" -}}
{{- if not $secret -}}
{{- fail "webui.sessionSecret.existingSecret is required when webui.enabled is true: the server refuses to start in webui mode without a session secret, and every Web UI pod in the cluster has to share the same one." -}}
{{- end -}}
{{- $sessionSecret := $webui.sessionSecret | default dict -}}
{{- if and (hasKey $sessionSecret "key") (not $sessionSecret.key) -}}
{{- fail "webui.sessionSecret.key is empty; set the key that holds the session secret in webui.sessionSecret.existingSecret." -}}
{{- end -}}
{{- if .Values.ingress.enabled -}}
{{- $webuiIngress := .Values.ingress.webui | default dict -}}
{{- if and (empty .Values.ingress.host) (empty $webuiIngress.host) -}}
{{- fail "ingress.webui.host is required when ingress.host is empty and the Web UI ingress is enabled." -}}
{{- end -}}
{{- end -}}
{{- if and .Values.ingress.enabled .Values.querier.enabled -}}
{{- $ingress := include "influxdb3-enterprise.webuiIngress" . | fromYaml -}}
{{- if eq $ingress.host .Values.ingress.host -}}
{{- fail "ingress.webui.host must differ from ingress.host when the WebUI and querier ingresses are enabled; both claim /." -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end }}

{{/* Shared Web UI ingress host and TLS selection for routing and cookies. */}}
{{- define "influxdb3-enterprise.webuiIngress" -}}
{{- $webuiIngress := .Values.ingress.webui | default dict -}}
{{- $host := default (printf "explorer.%s" .Values.ingress.host) $webuiIngress.host -}}
{{- $tls := $webuiIngress.tls -}}
{{- if and (not $tls) (eq $host .Values.ingress.host) -}}
{{- $tls = .Values.ingress.tls -}}
{{- end -}}
{{- toYaml (dict "host" $host "tls" ($tls | default list)) -}}
{{- end }}

{{/* Validate the dedicated authentication settings; extraEnv remains an override. */}}
{{- define "influxdb3-enterprise.validateUserAuth" -}}
{{- $userAuth := get (.Values.security | default dict) "userAuth" | default dict -}}
{{- $type := dig "type" "none" $userAuth -}}
{{- if not (has $type (list "none" "basic" "oauth" "basic,oauth" "oauth,basic")) -}}
{{- fail "security.userAuth.type must be none, basic, oauth, basic,oauth, or oauth,basic." -}}
{{- end -}}
{{- if ne $type "none" -}}
{{- if .Values.security.auth.disabled -}}
{{- fail "security.auth.disabled must be false when security.userAuth.type enables sign-in." -}}
{{- end -}}
{{- $methods := splitList "," $type -}}
{{- $jwt := get $userAuth "jwt" | default dict -}}
{{- if or (has "basic" $methods) (get $jwt "keyId") (get $jwt "existingSecret") -}}
{{- $_ := required "security.userAuth.jwt.keyId is required for JWT signing." (get $jwt "keyId") -}}
{{- $_ := required "security.userAuth.jwt.existingSecret is required for JWT signing." (get $jwt "existingSecret") -}}
{{- if and (hasKey $jwt "key") (not (get $jwt "key")) -}}
{{- fail "security.userAuth.jwt.key must not be empty." -}}
{{- end -}}
{{- end -}}
{{- if has "oauth" $methods -}}
{{- $oauth := get $userAuth "oauth" | default dict -}}
{{- $_ := required "security.userAuth.oauth.issuer is required for OAuth." (get $oauth "issuer") -}}
{{- $_ := required "security.userAuth.oauth.audience is required for OAuth." (get $oauth "audience") -}}
{{- if (.Values.webui | default dict).enabled -}}
{{- $_ := required "security.userAuth.oauth.clientId is required for Explorer OAuth sign-in." (get $oauth "clientId") -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- if and (hasKey $userAuth "rbacAuthoringDisabled") (not (kindIs "invalid" (get $userAuth "rbacAuthoringDisabled"))) (not (kindIs "bool" (get $userAuth "rbacAuthoringDisabled"))) -}}
{{- fail "security.userAuth.rbacAuthoringDisabled must be a boolean." -}}
{{- end -}}
{{- end }}

{{/* Authentication belongs in revisioned pod env, alongside the image and Secret refs. */}}
{{- define "influxdb3-enterprise.userAuthEnv" -}}
{{- $userAuth := get (.root.Values.security | default dict) "userAuth" | default dict -}}
{{- $type := get $userAuth "type" | default "none" -}}
{{- if ne $type "none" }}
- name: INFLUXDB3_USER_AUTH_TYPE
  value: {{ $type | quote }}
{{- $jwt := get $userAuth "jwt" | default dict -}}
{{- if get $jwt "existingSecret" }}
- name: INFLUXDB3_JWT_KEY_ID
  value: {{ get $jwt "keyId" | quote }}
- name: INFLUXDB3_JWT_PRIVATE_KEY
  valueFrom:
    secretKeyRef:
      name: {{ get $jwt "existingSecret" }}
      key: {{ get $jwt "key" | default "private-key.pem" }}
{{- end }}
{{- if has "oauth" (splitList "," $type) -}}
{{- $oauth := get $userAuth "oauth" | default dict -}}
{{- range $mapping := list
  (list "issuer" "INFLUXDB3_OAUTH_ISSUER")
  (list "audience" "INFLUXDB3_OAUTH_AUDIENCE")
  (list "clientId" "INFLUXDB3_OAUTH_CLIENT_ID")
  (list "scopes" "INFLUXDB3_OAUTH_SCOPES") }}
{{- with get $oauth (index $mapping 0) }}
- name: {{ index $mapping 1 }}
  value: {{ . | quote }}
{{- end }}
{{- end }}
{{- if and (eq (.componentName | default "") "webui") (not (hasKey .overrides "INFLUXDB3_WEBUI_PUBLIC_URI")) }}
- name: INFLUXDB3_WEBUI_PUBLIC_URI
  value: {{ include "influxdb3-enterprise.webuiPublicUri" .root | quote }}
{{- end }}
{{- end }}
{{- end }}
{{- if kindIs "bool" (get $userAuth "rbacAuthoringDisabled") }}
- name: INFLUXDB3_RBAC_AUTHORING_DISABLED
  value: {{ get $userAuth "rbacAuthoringDisabled" | quote }}
{{- end }}
{{- end }}

{{/* OAuth callback base URL: explicit URI first, then the browser-facing ingress. */}}
{{- define "influxdb3-enterprise.webuiPublicUri" -}}
{{- $webui := .Values.webui | default dict -}}
{{- if $webui.publicUri -}}
{{- if not (or (hasPrefix "http://" $webui.publicUri) (hasPrefix "https://" $webui.publicUri)) -}}
{{- fail "webui.publicUri must be an absolute HTTP or HTTPS URL." -}}
{{- end -}}
{{- trimSuffix "/" $webui.publicUri -}}
{{- else if .Values.ingress.enabled -}}
{{- $ingress := include "influxdb3-enterprise.webuiIngress" . | fromYaml -}}
{{- printf "%s://%s" (ternary "https" "http" (not (empty $ingress.tls))) $ingress.host -}}
{{- else -}}
{{- fail "webui.publicUri is required for Explorer OAuth sign-in when ingress.enabled is false." -}}
{{- end -}}
{{- end }}
