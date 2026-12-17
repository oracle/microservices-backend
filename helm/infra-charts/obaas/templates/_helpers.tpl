{{/*
Copyright (c) 2024, 2026, Oracle and/or its affiliates.
Licensed under the Universal Permissive License v1.0 as shown at http://oss.oracle.com/licenses/upl.
*/}}
{{/*
Expand the name of the chart.
*/}}
{{/*
Validate imagePullSecrets format.
Fails early with a clear message if imagePullSecrets is a bare string instead of a list.
*/}}
{{- define "obaas.validateImagePullSecrets" -}}
{{- if and .Values.global.imagePullSecrets (kindIs "string" .Values.global.imagePullSecrets) -}}
  {{- fail "global.imagePullSecrets must be a list, not a string. Use --set global.imagePullSecrets[0]=mysecret or set it as a list in your values file." -}}
{{- end -}}
{{- end -}}

{{/*
Image Pull Secrets Helper
Renders imagePullSecrets block with local-first fallback to global list, then to secretName.
Normalizes string items to {name: ...} objects for Kubernetes compatibility.
Usage: {{ include "obaas.imagePullSecrets" (dict "local" .Values.component.imagePullSecrets "global" .Values.global.imagePullSecrets "secretName" .Values.global.imagePullSecretName) | nindent 6 }}
*/}}
{{- define "obaas.imagePullSecrets" -}}
{{- $local := .local -}}
{{- $global := .global -}}
{{- if kindIs "string" $local -}}
  {{- $local = list $local -}}
{{- end -}}
{{- if kindIs "string" $global -}}
  {{- $global = list $global -}}
{{- end -}}
{{- if $local }}
imagePullSecrets:
  {{- range $local }}
  {{- if kindIs "string" . }}
  - name: {{ . | quote }}
  {{- else }}
  - {{ toYaml . | nindent 4 | trim }}
  {{- end }}
  {{- end }}
{{- else if $global }}
imagePullSecrets:
  {{- range $global }}
  {{- if kindIs "string" . }}
  - name: {{ . | quote }}
  {{- else }}
  - {{ toYaml . | nindent 4 | trim }}
  {{- end }}
  {{- end }}
{{- else if .secretName }}
imagePullSecrets:
  - name: {{ .secretName | quote }}
{{- end }}
{{- end }}

{{/*
Image Pull Secret Name Helper
Returns the name of the first image pull secret (local-first, fallback to global list, then secretName).
Handles both string items and {name: ...} objects.
Usage: {{ include "obaas.imagePullSecretName" (dict "local" .Values.component.imagePullSecrets "global" .Values.global.imagePullSecrets "secretName" .Values.global.imagePullSecretName) }}
*/}}
{{- define "obaas.imagePullSecretName" -}}
{{- $local := .local -}}
{{- $global := .global -}}
{{- if kindIs "string" $local -}}
  {{- $local = list $local -}}
{{- end -}}
{{- if kindIs "string" $global -}}
  {{- $global = list $global -}}
{{- end -}}
{{- if $local -}}
  {{- if kindIs "string" (index $local 0) -}}
    {{ index $local 0 }}
  {{- else -}}
    {{ (index $local 0).name }}
  {{- end -}}
{{- else if $global -}}
  {{- if kindIs "string" (index $global 0) -}}
    {{ index $global 0 }}
  {{- else -}}
    {{ (index $global 0).name }}
  {{- end -}}
{{- else if .secretName -}}
{{ .secretName }}
{{- else -}}
""
{{- end -}}
{{- end }}

{{/*
Expand the name of the chart.
*/}}
{{- define "obaas.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "obaas.fullname" -}}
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
{{- define "obaas.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "obaas.labels" -}}
obaas.sh/chart: {{ include "obaas.chart" . }}
{{ include "obaas.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "obaas.selectorLabels" -}}
app.kubernetes.io/name: {{ include "obaas.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Create the name of the service account to use
*/}}
{{- define "obaas.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "obaas.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{/*
Get the signoz authentication secret name
*/}}
{{- define "obaas.signoz.secretName" -}}
{{- if .Values.signoz.auth.existingSecret }}
{{- .Values.signoz.auth.existingSecret }}
{{- else }}
{{- print "signoz-authn" }}
{{- end }}
{{- end }}

{{/*
Compute the SigNoz subchart's fullname, mirroring signoz.fullname logic.
Honors signoz.nameOverride and signoz.fullnameOverride from parent values.
*/}}
{{- define "obaas.signoz.fullname" -}}
{{- if .Values.signoz.fullnameOverride -}}
{{- .Values.signoz.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- $name := default "signoz" .Values.signoz.nameOverride -}}
{{- if contains $name .Release.Name -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{- define "obaas.signoz.serviceURL" -}}
{{- printf "http://%s:%v" (include "obaas.signoz.fullname" .) .Values.signoz.signoz.service.port -}}
{{- end -}}

{{/*
Generate a random password for database credentials
*/}}
{{- define "obaas.randomPassword" -}}
  {{- $minLen := 16 -}}
  {{- $maxLen := 30 -}}
  {{- $one := int 1 -}}
  {{- $two := int 2 -}}

  {{- /* Random length between min and max */ -}}
  {{- $range := int (add (sub $maxLen $minLen) 1) -}}
  {{- $randOffset := int (randInt 0 $range) -}}
  {{- $length := add $minLen $randOffset -}}

  {{- /* Required characters: 2 upper, 2 lower, 2 digits, 2 special */ -}}
  {{- $upper1 := randAlpha $one | upper -}}
  {{- $upper2 := randAlpha $one | upper -}}
  {{- $lower1 := randAlpha $one | lower -}}
  {{- $lower2 := randAlpha $one | lower -}}
  {{- $digit1 := randNumeric $one -}}
  {{- $digit2 := randNumeric $one -}}
  {{- $start := randAlpha $one | lower -}}

  {{- /* Special characters, from "-" and "_" */ -}}
  {{- $specialChars := list "-" "_" -}}
  {{- $specialIndex1 := int (randInt 0 $two) -}}
  {{- $special1 := index $specialChars $specialIndex1 -}}
  {{- $specialIndex2 := int (randInt 0 $two) -}}
  {{- $special2 := index $specialChars $specialIndex2 -}}

  {{- /* Remaining characters to reach desired length (9 required chars above) */ -}}
  {{- $restLength := int (sub $length 9) -}}
  {{- $rest := randAlphaNum $restLength -}}

  {{- /* Final password: start with lowercase letter, then mix required chars */ -}}
  {{- $password := printf "%s%s%s%s%s%s%s%s%s%s" $start $upper1 $special1 $lower1 $digit1 $rest $upper2 $digit2 $special2 $lower2 -}}
  {{- $password -}}
{{- end }}

{{/*
Database Secret Name
*/}}
{{- define "obaas.databaseSecret" -}}
{{- if and .Values.database .Values.database.authN }}
  {{- $authN := .Values.database.authN | default dict }}
  {{- $secretName := $authN.secretName | default "" }}
  {{- if $secretName -}}
    {{- $secretName -}}
  {{- else -}}
    {{- printf "%s-db-authn" .Release.Name -}}
  {{- end -}}
{{- else -}}
  {{- printf "%s-db-authn" .Release.Name -}}
{{- end -}}
{{- end -}}

{{/*
Environment to include Database Authentication
*/}}
{{- define "obaas.database.authN" -}}
- name: DB_USERNAME
  valueFrom:
    secretKeyRef:
        name: {{ include "obaas.databaseSecret" . }}
        key: {{ if .Values.database.authN }}{{ default "username" .Values.database.authN.usernameKey }}{{ else }}username{{ end }}
- name: DB_PASSWORD
  valueFrom:
    secretKeyRef:
        name: {{ include "obaas.databaseSecret" . }}
        key: {{ if .Values.database.authN }}{{ default "password" .Values.database.authN.passwordKey }}{{ else }}password{{ end }}
- name: DB_DSN
  valueFrom:
    secretKeyRef:
        name: {{ include "obaas.databaseSecret" . }}
        key: {{ if .Values.database.authN }}{{ default "service" .Values.database.authN.serviceKey }}{{ else }}service{{ end }}
{{- end }}

{{- define "obaas.database.authN.username" -}}
{{- if .secret -}}
{{ $username := index ( index (.secret) "data" ) .key  }}
{{- if not $username }}
{{ fail (printf "db-authN secret does not contain username (key = %s)" .key) }}
{{- else -}}
{{ $username | b64dec }}
{{- end -}}
{{- else -}}
{{ fail "db-authN secret not provided" }}
{{- end -}}
{{- end }}

{{- define "obaas.database.authN.password" -}}
{{- if .secret -}}
{{ $password := index ( index (.secret) "data" ) .key  }}
{{- if not $password }}
{{ fail (printf "db-authN secret does not contain password (key = %s)" .key) }}
{{- else -}}
{{ $password | b64dec }}
{{- end -}}
{{- else -}}
{{ fail "db-authN secret not provided" }}
{{- end -}}
{{- end }}

{{- define "obaas.database.authN.service" -}}
{{- if .secret -}}
{{ $service := index ( index (.secret) "data" ) .key  }}
{{- if not $service }}
{{ fail (printf "db-authN secret does not contain service (key = %s)" .key) }}
{{- else -}}
{{ $service | b64dec }}
{{- end -}}
{{- else -}}
{{ fail "db-authN secret not provided" }}
{{- end -}}
{{- end }}

{{/*
Database ADB wallet secret name
*/}}
{{- define "obaas.databaseAdbWalletSecret" -}}
{{- printf "%s-adb-wallet-pass-%d" $.Release.Name $.Release.Revision -}}
{{- end -}}

{{- define "obaas.databaseAdbTnsAdminSecret" -}}
{{- printf "%s-adb-tns-admin-%d" $.Release.Name $.Release.Revision -}}
{{- end -}}

{{- define "obaas.ociConfigMapName" -}}
{{- printf "%s-oci-config" $.Release.Name -}}
{{- end -}}

{{- define "obaas.databaseTnsAdminSecret" -}}
{{- printf "%s-database-tns-admin-%d" $.Release.Name $.Release.Revision -}}
{{- end -}}

{{/*
Validate that database.other fields are provided when database type is OTHER.
Requires either 'dsn' OR all of (host, port, service_name).
*/}}
{{- define "obaas.database.validateOtherType" -}}
  {{- if .Values.database -}}
    {{- $dbType := .Values.database.type | default "" -}}

    {{- if eq $dbType "OTHER" -}}
      {{- $dsn := .Values.database.other.dsn -}}
      {{- $host := .Values.database.other.host -}}
      {{- $port := .Values.database.other.port -}}
      {{- $serviceName := .Values.database.other.service_name -}}

      {{- /* Check if dsn is provided and not empty */ -}}
      {{- $hasDsn := false -}}
      {{- if $dsn -}}
        {{- if and (kindIs "string" $dsn) (ne ($dsn | trim) "") -}}
          {{- $hasDsn = true -}}
        {{- end -}}
      {{- end -}}

      {{- /* Check if individual fields are provided */ -}}
      {{- $hasHost := false -}}
      {{- if $host -}}
        {{- if or (not (kindIs "string" $host)) (ne ($host | trim) "") -}}
          {{- $hasHost = true -}}
        {{- end -}}
      {{- end -}}

      {{- $hasPort := false -}}
      {{- if $port -}}
        {{- if or (not (kindIs "string" $port)) (ne ($port | trim) "") -}}
          {{- $hasPort = true -}}
        {{- end -}}
      {{- end -}}

      {{- $hasServiceName := false -}}
      {{- if $serviceName -}}
        {{- if or (not (kindIs "string" $serviceName)) (ne ($serviceName | trim) "") -}}
          {{- $hasServiceName = true -}}
        {{- end -}}
      {{- end -}}

      {{- /* Validate: must have either dsn OR all three individual fields */ -}}
      {{- if not $hasDsn -}}
        {{- if not (and $hasHost $hasPort $hasServiceName) -}}
          {{- fail "database.type is OTHER: must provide either 'dsn' OR all of (host, port, service_name)" -}}
        {{- end -}}
      {{- end -}}
    {{- end -}}
  {{- end -}}
{{- end -}}

{{/*
Validate that database configuration is present and uses a supported type.
*/}}
{{- define "obaas.database.validateType" -}}
  {{- if not .Values.database -}}
    {{- fail "database configuration is required. Set database.type to one of: SIDB-FREE, ADB-FREE, ADB-S, OTHER." -}}
  {{- end -}}
  {{- $dbType := .Values.database.type | default "" -}}
  {{- $validTypes := list "SIDB-FREE" "ADB-FREE" "ADB-S" "OTHER" -}}
  {{- if not (has $dbType $validTypes) -}}
    {{- fail (printf "database.type must be one of: SIDB-FREE, ADB-FREE, ADB-S, OTHER. Got: %q" $dbType) -}}
  {{- end -}}
{{- end -}}

{{/*
Config Server Helper
This helper is used to check if the Config Server database definitions are needed.
*/}}
{{- define "obaas.configServer.enabled" -}}
{{- index (index .Values "config-server") "enabled" -}}
{{- end -}}

{{/*
Database Type Helpers
These helpers provide consistent database type checking across templates.
*/}}
{{- define "obaas.database.type" -}}
{{- if .Values.database -}}
  {{- .Values.database.type -}}
{{- end -}}
{{- end -}}

{{- define "obaas.database.isSIDB" -}}
{{- eq (include "obaas.database.type" .) "SIDB-FREE" -}}
{{- end -}}

{{- define "obaas.database.isADBFree" -}}
{{- eq (include "obaas.database.type" .) "ADB-FREE" -}}
{{- end -}}

{{- define "obaas.database.isADBS" -}}
{{- eq (include "obaas.database.type" .) "ADB-S" -}}
{{- end -}}

{{- define "obaas.database.isOther" -}}
{{- eq (include "obaas.database.type" .) "OTHER" -}}
{{- end -}}

{{- define "obaas.database.isADB" -}}
{{- or (eq (include "obaas.database.type" .) "ADB-S") (eq (include "obaas.database.type" .) "ADB-FREE") -}}
{{- end -}}

{{- define "obaas.database.isContainerDB" -}}
{{- or (eq (include "obaas.database.type" .) "SIDB-FREE") (eq (include "obaas.database.type" .) "ADB-FREE") -}}
{{- end -}}

{{- define "obaas.database.needsPrivAuth" -}}
{{- or (eq (include "obaas.database.isADBS" .) "true") (eq (include "obaas.database.isOther" .) "true") -}}
{{- end -}}

{{/*
Whether a non-empty privileged authentication Secret name was provided.
*/}}
{{- define "obaas.database.hasPrivAuthN" -}}
  {{- $secretName := "" -}}
  {{- if and .Values.database .Values.database.privAuthN .Values.database.privAuthN.secretName -}}
    {{- if kindIs "string" .Values.database.privAuthN.secretName -}}
      {{- $secretName = .Values.database.privAuthN.secretName | trim -}}
    {{- end -}}
  {{- end -}}
  {{- ne $secretName "" -}}
{{- end -}}

{{/*
Container databases are always initialized. For external databases, providing
privAuthN.secretName opts in to initialization; omitting it means the database
and application user were provisioned outside this chart.
*/}}
{{- define "obaas.database.shouldInitialize" -}}
{{- or (eq (include "obaas.database.isContainerDB" .) "true") (eq (include "obaas.database.hasPrivAuthN" .) "true") -}}
{{- end -}}

{{/*
An external database without privileged credentials cannot have an application
user generated by the chart, so it must reference an existing authN Secret.
*/}}
{{- define "obaas.database.validateExternalAuthN" -}}
  {{- if .Values.database -}}
    {{- if and (eq (include "obaas.database.needsPrivAuth" .) "true") (ne (include "obaas.database.hasPrivAuthN" .) "true") -}}
      {{- $secretName := "" -}}
      {{- if .Values.database.authN -}}
        {{- if .Values.database.authN.secretName -}}
          {{- if kindIs "string" .Values.database.authN.secretName -}}
            {{- $secretName = .Values.database.authN.secretName | trim -}}
          {{- end -}}
        {{- end -}}
      {{- end -}}
      {{- if eq $secretName "" -}}
        {{- $dbType := include "obaas.database.type" . -}}
        {{- fail (printf "database.type is %s: authN.secretName is REQUIRED when privAuthN.secretName is not specified. Provide an existing application-user Secret, or provide privAuthN.secretName to let the chart initialize the database user." $dbType) -}}
      {{- end -}}
    {{- end -}}
  {{- end -}}
{{- end -}}

{{/*
Database Service Name Helper
Returns the short database type prefix (sidb or adb) for service naming.
*/}}
{{- define "obaas.database.dbName" -}}
{{- $dbType := include "obaas.database.type" . -}}
{{- if $dbType -}}
  {{- lower (split "-" $dbType)._0 -}}
{{- end -}}
{{- end -}}

{{/*
Database Data PVC Name
*/}}
{{- define "obaas.database.dataPvcName" -}}
{{- printf "%s-%s-data" (include "obaas.fullname" .) (include "obaas.database.dbName" .) -}}
{{- end -}}

{{/*
Validate that if oci_config.configMapName is specified,
then none of the other OCI config values (tenancy, user, fingerprint, region) should be provided.
*/}}
{{- define "obaas.ociConfig.validate" -}}
  {{- if $.Values.database.oci_config -}}
    {{- $configMapName := "" -}}
    {{- if $.Values.database.oci_config.configMapName -}}
      {{- if kindIs "string" $.Values.database.oci_config.configMapName -}}
        {{- $configMapName = $.Values.database.oci_config.configMapName | trim -}}
      {{- end -}}
    {{- end -}}

    {{- $tenancy := "" -}}
    {{- if $.Values.database.oci_config.tenancy -}}
      {{- if kindIs "string" $.Values.database.oci_config.tenancy -}}
        {{- $tenancy = $.Values.database.oci_config.tenancy | trim -}}
      {{- end -}}
    {{- end -}}

    {{- $user := "" -}}
    {{- if $.Values.database.oci_config.user -}}
      {{- if kindIs "string" $.Values.database.oci_config.user -}}
        {{- $user = $.Values.database.oci_config.user | trim -}}
      {{- end -}}
    {{- end -}}

    {{- $fingerprint := "" -}}
    {{- if $.Values.database.oci_config.fingerprint -}}
      {{- if kindIs "string" $.Values.database.oci_config.fingerprint -}}
        {{- $fingerprint = $.Values.database.oci_config.fingerprint | trim -}}
      {{- end -}}
    {{- end -}}

    {{- $region := "" -}}
    {{- if $.Values.database.oci_config.region -}}
      {{- if kindIs "string" $.Values.database.oci_config.region -}}
        {{- $region = $.Values.database.oci_config.region | trim -}}
      {{- end -}}
    {{- end -}}

    {{- /* If configMapName is provided, ensure no other config values are provided */ -}}
    {{- if ne $configMapName "" -}}
      {{- if or (ne $tenancy "") (ne $user "") (ne $fingerprint "") (ne $region "") -}}
        {{- fail "database.oci_config.configMapName is specified: you cannot also provide tenancy, user, fingerprint, or region. Either provide configMapName to reference an existing ConfigMap, OR provide the config values to create a new ConfigMap." -}}
      {{- end -}}
    {{- end -}}
  {{- end -}}
{{- end -}}

{{/*
Database Privileged Secret Name (for SIDB-FREE/ADB-FREE admin user)
*/}}
{{- define "obaas.databasePrivSecret" -}}
{{- if and .Values.database .Values.database.privAuthN }}
  {{- $authN := .Values.database.privAuthN | default dict }}
  {{- $secretName := $authN.secretName | default "" }}
  {{- if $secretName -}}
    {{- $secretName -}}
  {{- else -}}
    {{- printf "%s-db-priv-authn" .Release.Name -}}
  {{- end -}}
{{- else -}}
  {{- printf "%s-db-priv-authn" .Release.Name -}}
{{- end -}}
{{- end }}

{{/*
Database Service Value
Computes the database service/connection string based on database type.
For container DBs (SIDB-FREE, ADB-FREE): computed from release name
For external DBs (ADB-S, OTHER): retrieved from user-provided privAuthN secret
*/}}
{{- define "obaas.database.serviceValue" -}}
{{- if eq (include "obaas.database.isContainerDB" .) "true" -}}
{{ include "obaas.fullname" . }}-{{ include "obaas.database.dbName" . }}:1521/FREEPDB1
{{- else if eq (include "obaas.database.needsPrivAuth" .) "true" -}}
{{- $privSecretName := .Values.database.privAuthN.secretName -}}
{{- $privSecretNs := .Values.database.privAuthN.secretNamespace | default .Release.Namespace -}}
{{- $privServiceKey := .Values.database.privAuthN.serviceKey | default "service" -}}
{{- $privSecret := lookup "v1" "Secret" $privSecretNs $privSecretName -}}
{{- if not $privSecret -}}
{{- fail (printf "privAuthN secret '%s' not found in namespace '%s'" $privSecretName $privSecretNs) -}}
{{- end -}}
{{- $serviceValue := index $privSecret.data $privServiceKey | default "" -}}
{{- if not $serviceValue -}}
{{- fail (printf "privAuthN secret '%s' does not contain service key '%s'" $privSecretName $privServiceKey) -}}
{{- end -}}
{{ $serviceValue | b64dec }}
{{- end -}}
{{- end -}}

{{/*
OTMM console effective enablement.
The console only makes sense when there is a coordinator and/or workflow server
for it to front, so an explicit console.enabled is overridden to off when both
coordinator and workflowServer are disabled.
*/}}
{{- define "otmm.console.enabled" -}}
{{- and .Values.otmm.console.enabled (or .Values.otmm.coordinator.enabled .Values.otmm.workflowServer.enabled) -}}
{{- end -}}

{{/* Validate only explicitly requested destructive SigNoZ replacement. */}}
{{- define "obaas.signozUpgrade.validate" -}}
{{- if and .Release.IsUpgrade (eq (.Values.signozUpgrade.mode | default "") "destructive-replace") (not .Values.signozUpgrade.confirmDataLoss) -}}
{{- fail "signozUpgrade.confirmDataLoss=true is required for destructive SigNoZ replacement." -}}
{{- end -}}
{{- end -}}
