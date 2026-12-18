{{/*
Expand the name of the chart.
*/}}
{{- define "influxdb3-core.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
*/}}
{{- define "influxdb3-core.fullname" -}}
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
Create chart name and version as used by the chart label.
*/}}
{{- define "influxdb3-core.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "influxdb3-core.selectorLabels" -}}
app.kubernetes.io/name: {{ include "influxdb3-core.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "influxdb3-core.labels" -}}
helm.sh/chart: {{ include "influxdb3-core.chart" . }}
{{ include "influxdb3-core.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Service account name
*/}}
{{- define "influxdb3-core.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "influxdb3-core.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{/*
Image reference
*/}}
{{- define "influxdb3-core.image" -}}
{{- $registry := .Values.image.registry }}
{{- $repository := .Values.image.repository }}
{{- printf "%s/%s:%s" $registry $repository (include "influxdb3-core.imageTag" .) }}
{{- end }}

{{/*
Object storage secret name
*/}}
{{- define "influxdb3-core.objectStorageSecretName" -}}
{{- $default := printf "%s-object-storage" (include "influxdb3-core.fullname" .) -}}
{{- if eq .Values.objectStorage.type "s3" -}}
{{- default $default .Values.objectStorage.s3.existingSecret -}}
{{- else if eq .Values.objectStorage.type "google" -}}
{{- default $default .Values.objectStorage.google.existingSecret -}}
{{- else if eq .Values.objectStorage.type "azure" -}}
{{- default $default .Values.objectStorage.azure.existingSecret -}}
{{- else -}}
{{- $default -}}
{{- end -}}
{{- end }}

{{/*
TLS secret name
*/}}
{{- define "influxdb3-core.tlsSecretName" -}}
{{- default (printf "%s-tls" (include "influxdb3-core.fullname" .)) .Values.security.tls.existingSecret }}
{{- end }}

{{- define "influxdb3-core.loopbackBindPattern" -}}
^(127(\.[0-9]{1,3}){3}|\[[0:]*:0{0,3}1\]):[0-9]+$
{{- end }}

{{/*
Validate chart configuration
*/}}
{{- define "influxdb3-core.validate" -}}
{{- $type := .Values.objectStorage.type -}}
{{- if not (has $type (list "file" "memory" "memory-throttled" "s3" "google" "azure")) }}
{{- fail (printf "Invalid objectStorage.type: %s. Must be one of: file, memory, memory-throttled, s3, google, azure" $type) }}
{{- end }}
{{- if not (has .Values.security.tls.minVersion (list "tls-1.2" "tls-1.3")) }}
{{- fail "Invalid security.tls.minVersion. Must be one of: tls-1.2, tls-1.3." }}
{{- end }}
{{- range .Values.security.auth.disableAuthz }}
{{- if not (has . (list "health" "ping" "metrics" "ready" "pprof")) }}
{{- fail (printf "Invalid security.auth.disableAuthz endpoint: %s. Must be one of: health, ping, metrics, ready, pprof." .) }}
{{- end }}
{{- end }}
{{- $authFlagChecks := dict -}}
{{- $unsetVars := "" -}}
{{- $unsetVarsKnown := true -}}
{{- $exemptions := .Values.security.auth.disableAuthz -}}
{{- $exemptionsKnown := true -}}
{{- $hasLegacyDataDir := false -}}
{{- $dataDirValueFrom := dict -}}
{{- range .Values.extraEnv -}}
{{- if has .name (list "INFLUXDB3_WITHOUT_AUTH" "INFLUXDB3_START_WITHOUT_AUTH") -}}
{{- $literalFalse := and (not .valueFrom) (eq (get . "value" | toString) "false") -}}
{{- $_ := set $authFlagChecks .name $literalFalse -}}
{{- else if eq .name "INFLUXDB3_DISABLE_AUTHZ" -}}
{{- $value := get . "value" | toString -}}
{{- $exemptionsKnown = and $exemptionsKnown (not .valueFrom) (not (contains "$(" $value)) -}}
{{- $exemptions = list -}}
{{- range splitList "," $value -}}
{{- $exemptions = append $exemptions (trim .) -}}
{{- end -}}
{{- else if eq .name "INFLUXDB3_UNSET_VARS" -}}
{{- $unsetVars = get . "value" | toString -}}
{{- $unsetVarsKnown = and (not .valueFrom) (not (contains "$(" $unsetVars)) -}}
{{- else if eq .name "INFLUXDB3_DB_DIR" -}}
{{- $hasLegacyDataDir = true -}}
{{- else if eq .name "INFLUXDB3_DATA_DIR" -}}
{{- $dataDirValueFrom = .valueFrom -}}
{{- end -}}
{{- end -}}
{{/* Mirror the ConfigMap auth flags before applying entrypoint unsets. */}}
{{- if and .Values.security.auth.disabled (not (hasKey $authFlagChecks "INFLUXDB3_START_WITHOUT_AUTH")) -}}
{{- $_ := set $authFlagChecks "INFLUXDB3_START_WITHOUT_AUTH" false -}}
{{- if not (hasKey $authFlagChecks "INFLUXDB3_WITHOUT_AUTH") -}}
{{- $_ := set $authFlagChecks "INFLUXDB3_WITHOUT_AUTH" false -}}
{{- end -}}
{{- end -}}
{{- range regexFindAll `\S+` $unsetVars -1 -}}
{{- $_ := unset $authFlagChecks . -}}
{{- if eq . "INFLUXDB3_DISABLE_AUTHZ" -}}
{{- $exemptions = list -}}
{{- $exemptionsKnown = true -}}
{{- end -}}
{{- end -}}
{{- $version := include "influxdb3-core.targetProductVersion" . -}}
{{- $checkAuth := dig "INFLUXDB3_START_WITHOUT_AUTH" true $authFlagChecks -}}
{{- if semverCompare ">=3.11.0" $version -}}
{{- $checkAuth = dig "INFLUXDB3_WITHOUT_AUTH" $checkAuth $authFlagChecks -}}
{{- end -}}
{{- $checkAuth = and $checkAuth $exemptionsKnown $unsetVarsKnown -}}
{{- if and $checkAuth .Values.probes.enabled (not (has "health" $exemptions)) }}
{{- fail "probes.enabled=true requires unauthenticated access to /health. Check security.auth.disableAuthz and INFLUXDB3_DISABLE_AUTHZ in extraEnv." }}
{{- end }}
{{- if and $checkAuth .Values.serviceMonitor.enabled (not (has "metrics" $exemptions)) }}
{{- fail "serviceMonitor.enabled=true requires unauthenticated access to /metrics. Check security.auth.disableAuthz and INFLUXDB3_DISABLE_AUTHZ in extraEnv." }}
{{- end }}
{{- if and (eq $type "file") $hasLegacyDataDir (semverCompare ">=3.11.0" $version) -}}
{{- range $source := $dataDirValueFrom -}}
{{- if and $source $source.optional -}}
{{- fail "objectStorage.type=file cannot combine INFLUXDB3_DB_DIR with an optional INFLUXDB3_DATA_DIR reference in extraEnv. Make INFLUXDB3_DATA_DIR required, or remove it to keep INFLUXDB3_DB_DIR in effect." -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- $tlsCa := .Values.objectStorage.tlsCa | default dict -}}
{{- if and (get $tlsCa "certPath") (get $tlsCa "existingSecret") }}
{{- fail "Set only one of objectStorage.tlsCa.certPath or objectStorage.tlsCa.existingSecret." }}
{{- end }}
{{- if eq $type "s3" }}
{{- $s3 := .Values.objectStorage.s3 }}
{{- if and $s3.existingSecret (or $s3.accessKeyId $s3.secretAccessKey $s3.sessionToken $s3.credentialsFile) }}
{{- fail "Set objectStorage.s3.existingSecret without inline credentials or credentialsFile." }}
{{- end }}
{{- if and $s3.credentialsFile (or $s3.accessKeyId $s3.secretAccessKey $s3.sessionToken) }}
{{- fail "Set objectStorage.s3.credentialsFile without inline S3 credentials." }}
{{- end }}
{{- if or (and $s3.accessKeyId (not $s3.secretAccessKey)) (and $s3.secretAccessKey (not $s3.accessKeyId)) }}
{{- fail "objectStorage.s3.accessKeyId and objectStorage.s3.secretAccessKey must be set together." }}
{{- end }}
{{- if and $s3.sessionToken (not (and $s3.accessKeyId $s3.secretAccessKey)) }}
{{- fail "objectStorage.s3.sessionToken requires accessKeyId and secretAccessKey." }}
{{- end }}
{{- end }}
{{- if eq $type "google" }}
{{- if and .Values.objectStorage.google.existingSecret .Values.objectStorage.google.serviceAccountJson }}
{{- fail "Set either objectStorage.google.existingSecret or serviceAccountJson, not both." }}
{{- end }}
{{- if not (or .Values.objectStorage.google.existingSecret .Values.objectStorage.google.serviceAccountJson) }}
{{- fail "objectStorage.type=google requires objectStorage.google.existingSecret or serviceAccountJson." }}
{{- end }}
{{- end }}
{{- if eq $type "azure" }}
{{- $azure := .Values.objectStorage.azure }}
{{- if and $azure.existingSecret (or $azure.storageAccount $azure.accessKey) }}
{{- fail "Set either objectStorage.azure.existingSecret or inline Azure credentials, not both." }}
{{- end }}
{{- if and (not $azure.existingSecret) (not (and $azure.storageAccount $azure.accessKey)) }}
{{- fail "objectStorage.type=azure requires existingSecret or both storageAccount and accessKey." }}
{{- end }}
{{- end }}
{{- $adminToken := .Values.security.auth.adminToken | default dict -}}
{{- if and (get $adminToken "existingSecret") (get $adminToken "file") }}
{{- fail "Set only one of security.auth.adminToken.existingSecret or security.auth.adminToken.file." }}
{{- end }}
{{- $recovery := get $adminToken "recovery" | default dict -}}
{{- $allowNonLoopback := get $recovery "allowNonLoopback" -}}
{{- if and (hasKey $recovery "allowNonLoopback") (not (kindIs "bool" $allowNonLoopback)) -}}
{{- fail "security.auth.adminToken.recovery.allowNonLoopback must be a boolean (true or false)." -}}
{{- end -}}
{{- $bind := get $recovery "httpBind" -}}
{{- $loopback := regexMatch (include "influxdb3-core.loopbackBindPattern" .) (toString $bind) -}}
{{- if and $bind (not $loopback) (not $allowNonLoopback) -}}
{{- fail "Non-loopback recovery.httpBind requires security.auth.adminToken.recovery.allowNonLoopback=true. Use a loopback address or remove httpBind to disable recovery." -}}
{{- end -}}
{{- $processingEngine := .Values.processingEngine | default dict -}}
{{- $packageManager := get $processingEngine "packageManager" | default "" -}}
{{- if and $packageManager (not (has $packageManager (list "discover" "pip" "uv" "disabled"))) }}
{{- fail "Invalid processingEngine.packageManager. Must be one of: discover, pip, uv, disabled." }}
{{- end }}
{{- $persistence := get $processingEngine "persistence" | default dict -}}
{{- if and (get $persistence "enabled") (not (get $processingEngine "pluginDir")) }}
{{- fail "processingEngine.pluginDir is required when processingEngine.persistence.enabled=true." }}
{{- end }}
{{- include "influxdb3-core.validateUpgradeBoundaryAcknowledgement" . }}
{{- $_ := include "influxdb3-core.checkShutdownConfig" . }}
{{- include "influxdb3-core.validateMemorySizes" . }}
{{- end }}

{{/*
Object storage credential environment variables
*/}}
{{- define "influxdb3-core.objectStorageEnv" -}}
{{- $secret := include "influxdb3-core.objectStorageSecretName" . }}
{{- if eq .Values.objectStorage.type "s3" }}
{{- if or .Values.objectStorage.s3.existingSecret .Values.objectStorage.s3.accessKeyId }}
- name: AWS_ACCESS_KEY_ID
  valueFrom:
    secretKeyRef:
      name: {{ $secret }}
      key: access-key-id
- name: AWS_SECRET_ACCESS_KEY
  valueFrom:
    secretKeyRef:
      name: {{ $secret }}
      key: secret-access-key
- name: AWS_SESSION_TOKEN
  valueFrom:
    secretKeyRef:
      name: {{ $secret }}
      key: session-token
      optional: true
{{- end }}
{{- else if eq .Values.objectStorage.type "azure" }}
- name: AZURE_STORAGE_ACCOUNT
  valueFrom:
    secretKeyRef:
      name: {{ $secret }}
      key: storage-account
- name: AZURE_STORAGE_ACCESS_KEY
  valueFrom:
    secretKeyRef:
      name: {{ $secret }}
      key: access-key
{{- end }}
{{- end }}

{{/*
Pod name environment for stable StatefulSet node IDs
*/}}
{{- define "influxdb3-core.podNameEnv" -}}
- name: POD_NAME
  valueFrom:
    fieldRef:
      fieldPath: metadata.name
{{- end }}

{{/*
Probe configuration
*/}}
{{- define "influxdb3-core.probes" -}}
{{- if .Values.probes.enabled }}
{{- range $name := list "liveness" "readiness" "startup" }}
{{ $name }}Probe:
  httpGet:
    path: /health
    port: http
    {{- if $.Values.security.tls.enabled }}
    scheme: HTTPS
    {{- end }}
  {{- toYaml (get $.Values.probes $name) | nindent 2 }}
{{- end }}
{{- end }}
{{- end }}

{{- define "influxdb3-core.quote" -}}
{{- if not (kindIs "invalid" .) -}}
{{- include "influxdb3-core.plainInteger" . | quote -}}
{{- end -}}
{{- end }}

{{- define "influxdb3-core.annotations" -}}
{{- $annotations := dict }}
{{- range $key, $value := . }}
{{- $_ := set $annotations $key (include "influxdb3-core.plainInteger" $value) }}
{{- end }}
{{- toYaml $annotations }}
{{- end }}

{{- define "influxdb3-core.plainInteger" -}}
{{- if not (kindIs "invalid" .) -}}
{{- if and (kindIs "float64" .) (eq (floor .) .) -}}
{{- printf "%.0f" . -}}
{{- else -}}
{{- toString . -}}
{{- end -}}
{{- end -}}
{{- end }}

{{- define "influxdb3-core.legacyMemorySize" -}}
{{- $raw := . | toString | trim | lower -}}
{{- if hasSuffix "tb" $raw -}}
{{- $tb := trimSuffix "tb" $raw | trim | trimPrefix "+" -}}
{{- $tb = regexReplaceAll "^0+([0-9])" $tb "${1}" -}}
{{- /* 2^24 - 1 TB fits in the server’s 64-bit byte count. */ -}}
{{- if or (gt (len $tb) 8) (gt (atoi $tb) 16777215) -}}
{{- fail (printf "Memory size %q exceeds the maximum supported size of 16777215tb." $raw) -}}
{{- end -}}
{{- printf "%dgb" (mul (atoi $tb) 1024) | quote -}}
{{- else if hasSuffix "%" $raw -}}
{{- printf "%s%%" (trimSuffix "%" $raw | trim) | quote -}}
{{- else -}}
{{- $raw | quote -}}
{{- end -}}
{{- end }}

{{- define "influxdb3-core.validateMemorySize" -}}
{{- $key := .key -}}
{{- $raw := .value | toString | trim | lower -}}
{{- $shown := include "influxdb3-core.plainInteger" .value -}}
{{- $units := "a unit suffix the server accepts (b, kb, mb, gb, tb - all 1024-based)" -}}
{{- if eq $raw "" -}}
{{- fail (printf "%s is set to an empty value. Remove the key to use the server default, or give it %s." $key $units) -}}
{{- end -}}
{{- if hasSuffix "%" $raw -}}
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
{{- fail (printf "%s must carry %s or be a percentage, got %q. Bare numbers and Kubernetes suffixes such as Gi are rejected by InfluxDB and the pod will not start." $key $units $shown) -}}
{{- end -}}
{{- end }}

{{- define "influxdb3-core.validateMemorySizeKey" -}}
{{- if and (hasKey .src .name) (not (kindIs "invalid" (get .src .name))) -}}
{{- include "influxdb3-core.validateMemorySize" (dict "key" .key "value" (get .src .name)) -}}
{{- end -}}
{{- end }}

{{- define "influxdb3-core.terminationGracePeriodValue" -}}
{{- $v := index (.Values.shutdown | default dict) "terminationGracePeriodSeconds" -}}
{{- if ne $v nil -}}
{{- regexReplaceAll "^0+([0-9])" (include "influxdb3-core.plainInteger" $v | trim) "${1}" -}}
{{- end -}}
{{- end }}

{{- define "influxdb3-core.checkShutdownConfig" -}}
{{- $shutdown := .Values.shutdown | default dict -}}
{{- $hasGrace := ne (index $shutdown "terminationGracePeriodSeconds") nil -}}
{{- $grace := include "influxdb3-core.terminationGracePeriodValue" . -}}
{{/* kubelet holds the grace period as nanoseconds in an int64, which ends near 9.2e9 seconds. */}}
{{- if and $hasGrace (not (regexMatch "^(0|[1-9][0-9]{0,8})$" $grace)) -}}
{{- fail (printf "shutdown.terminationGracePeriodSeconds must be a whole number of seconds from 0 to 999999999, got %q." $grace) -}}
{{- end -}}
{{- $graceMs := mul ($grace | atoi) 1000 -}}
{{- $timeout := index $shutdown "timeout" -}}
{{- $timeoutKey := "shutdown.timeout" -}}
{{- $version := include "influxdb3-core.targetProductVersion" . -}}
{{- $timeoutUnset := false -}}
{{- $unsetVarsKnown := true -}}
{{- if semverCompare ">=3.11.0" $version -}}
{{- range .Values.extraEnv -}}
{{- if eq .name "INFLUXDB3_SHUTDOWN_TIMEOUT" -}}
{{- $timeoutKey = .name -}}
{{- $timeout = ternary (get . "value" | toString) "" (not .valueFrom) -}}
{{- else if eq .name "INFLUXDB3_UNSET_VARS" -}}
{{- $unsetVars := get . "value" | toString -}}
{{- $unsetVarsKnown = and (not .valueFrom) (not (contains "$(" $unsetVars)) -}}
{{- $timeoutUnset = has "INFLUXDB3_SHUTDOWN_TIMEOUT" (regexFindAll `\S+` $unsetVars -1) -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- if and (not $unsetVarsKnown) (not $timeoutUnset) (ne $timeout nil) -}}
{{- if and $hasGrace (lt $graceMs 30000) -}}
INFLUXDB3_UNSET_VARS may restore the server's 30s shutdown timeout, exceeding the configured {{ $grace }}s grace period.
{{- end -}}
{{- else if and (not $timeoutUnset) (ne $timeout nil) -}}
{{- $raw := $timeout | toString | trim -}}
{{/* humantime's units, longest spelling first so regexFindAll does not stop at m in ms. */}}
{{- $unit := "nanos|nsec|ns|usec|us|µs|millis|msec|ms|seconds|second|secs|sec|s|minutes|minute|mins|min|months|month|m|hours|hour|hrs|hr|h|days|day|d|weeks|week|wks|wk|w|M|years|year|yrs|yr|y" -}}
{{- $number := "[0-9]{1,18}(\\.[0-9]{1,19})?" -}}
{{- if eq $raw "0" -}}
{{/* humantime's bare zero: no drain */}}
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
{{/* A zero timeout skips the drain, so there is nothing to outlast. */}}
{{- if and $hasGrace (gt $drainMs 0.0) (le (float64 $graceMs) $drainMs) -}}
{{- fail (printf "shutdown.terminationGracePeriodSeconds (%s) is not longer than %s (%s), so kubelet sends SIGKILL before the drain finishes. The server also finishes its background shutdown before the drain starts, so leave a margin beyond the timeout." $grace $timeoutKey $raw) -}}
{{- else if and (not $hasGrace) (ge $drainMs 30000.0) -}}
{{- $message := printf "%s reaches or exceeds Kubernetes' default 30s pod grace period. Set shutdown.terminationGracePeriodSeconds to leave time for the drain and background shutdown." $timeoutKey -}}
{{- if eq $timeoutKey "shutdown.timeout" -}}
{{- fail $message -}}
{{- end -}}
{{ $message }}
{{- end -}}
{{- else if and $hasGrace (eq $timeoutKey "shutdown.timeout") -}}
{{- fail (printf "shutdown.timeout (%s) cannot be compared with shutdown.terminationGracePeriodSeconds. Write it as a duration such as 1.5s or 1h 30m, or remove terminationGracePeriodSeconds." $raw) -}}
{{- end -}}
{{- else if and $hasGrace (lt $graceMs 30000) -}}
{{- if $timeoutUnset -}}
{{- fail (printf "INFLUXDB3_UNSET_VARS removes INFLUXDB3_SHUTDOWN_TIMEOUT, restoring the server's 30s default. Raise shutdown.terminationGracePeriodSeconds (%s) to at least 30 or remove INFLUXDB3_SHUTDOWN_TIMEOUT from INFLUXDB3_UNSET_VARS." $grace) -}}
{{- end -}}
{{- fail (printf "shutdown.terminationGracePeriodSeconds (%s) is shorter than the server's default drain of 30s, so kubelet sends SIGKILL before the drain can finish. Raise it to at least 30, or set a shorter shutdown.timeout." $grace) -}}
{{- end -}}
{{- end }}

{{- define "influxdb3-core.upgradeBoundary" -}}
3.12
{{- end }}

{{- define "influxdb3-core.validateUpgradeBoundaryAcknowledgement" -}}
{{- $boundary := include "influxdb3-core.upgradeBoundary" . -}}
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
{{- $name := printf "%s-config" (include "influxdb3-core.fullname" .) -}}
{{- $configMap := lookup "v1" "ConfigMap" .Release.Namespace $name | default dict -}}
{{- $recorded := dig "metadata" "annotations" "influxdata.com/upgrade-boundary-applied" "" $configMap -}}
{{- if and $recorded (not (regexMatch "^[0-9]+\\.[0-9]+$" $recorded)) -}}
{{- fail (printf "influxdata.com/upgrade-boundary-applied on ConfigMap %q must use X.Y form; got %q." $name $recorded) -}}
{{- end -}}
{{- $targetVersion := include "influxdb3-core.targetProductVersion" . -}}
{{- $requiresBoundary := semverCompare (printf ">=%s-0" $boundaryVersion) $targetVersion -}}
{{- $alreadyApplied := false -}}
{{- if $recorded -}}
{{- $alreadyApplied = semverCompare (printf ">=%s" $boundaryVersion) (printf "%s.0" $recorded) -}}
{{- end -}}
{{- if and .Release.IsUpgrade $requiresBoundary (not $alreadyApplied) (ne $acknowledgement $boundary) -}}
{{- fail (printf "Could not verify influxdata.com/upgrade-boundary-applied>=%s on ConfigMap %q. Back up the Core catalog and follow UPGRADING-3.10-TO-3.12.md, then set acknowledgeUpgrade: %q for the one-time upgrade or client-side preview." $boundary $name $boundary) -}}
{{- end -}}
{{- end }}

{{/*
Resolve the required product version from the image tag or image.productVersion.
A suffix after -core denotes a packaging revision of the official binary.
*/}}
{{- define "influxdb3-core.targetProductVersion" -}}
{{- $tag := include "influxdb3-core.imageTag" . -}}
{{- $releaseTag := regexReplaceAll `@sha256:[0-9a-f]{64}$` $tag "" -}}
{{- $recognizedTag := $releaseTag | regexFind `^v?[0-9]+\.[0-9]+\.[0-9]+-core(-[A-Za-z0-9._-]+)?$` -}}
{{- $tagVersion := $recognizedTag | splitList "-core" | first | trimPrefix "v" -}}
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
{{- fail (printf "image.tag %q does not identify an InfluxDB 3 Core version. Set image.productVersion to the version in the image, such as \"3.12.3\"." $tag) -}}
{{- end -}}
{{- $tagVersion | default $declaredVersion -}}
{{- end }}

{{/*
Effective image tag.
*/}}
{{- define "influxdb3-core.imageTag" -}}
{{- .Values.image.tag | default (printf "%s-core" .Chart.AppVersion) -}}
{{- end }}

{{/*
Validate only the newer size keys. Legacy aliases retain their original parsing.
*/}}
{{- define "influxdb3-core.validateMemorySizes" -}}
{{- $memory := .Values.memory | default dict -}}
{{- range $name := list "execMemPoolSize" "forceSnapshotMemSize" -}}
{{- include "influxdb3-core.validateMemorySizeKey" (dict "src" $memory "name" $name "key" (printf "memory.%s" $name)) -}}
{{- end -}}
{{- include "influxdb3-core.validateMemorySizeKey" (dict "src" (.Values.caching | default dict) "name" "fileCacheSize" "key" "caching.fileCacheSize") -}}
{{- end }}
