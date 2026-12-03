{{/* Keep valid short filename stems unchanged. Hash changed names to avoid truncation collisions. */}}
{{- define "signoz-dashboards.safeName" -}}
{{- $original := . -}}
{{- $normalized := regexReplaceAll "[^a-z0-9-]+" (lower $original) "-" | trimAll "-" -}}
{{- if and (eq $original $normalized) (le (len $normalized) 63) (ne $normalized "") -}}
{{- $normalized -}}
{{- else -}}
{{- printf "%s-%s" ($normalized | default "dashboard" | trunc 54 | trimSuffix "-") (sha256sum $original | trunc 8) -}}
{{- end -}}
{{- end -}}

{{- define "signoz-dashboards.configMapName" -}}
{{- if hasPrefix "alerts/" . -}}
{{- include "signoz-dashboards.safeName" (printf "alert-%s" (base . | trimSuffix ".json")) -}}
{{- else -}}
{{- include "signoz-dashboards.safeName" (base . | trimSuffix ".json") -}}
{{- end -}}
{{- end -}}

{{/* Resolve bundled files and runtime documents into a shared ConfigMap and mount inventory. */}}
{{- define "signoz-dashboards.documents" -}}
{{- $documents := dict -}}
{{- range $kind := list "dashboards" "alerts" -}}
  {{- $entries := dict -}}
  {{- if $.Values.includeBundled -}}
    {{- range $path, $_ := $.Files.Glob (printf "%s/*.json" $kind) -}}
      {{- $_ := set $entries (base $path) (dict "name" (include "signoz-dashboards.configMapName" $path) "content" ($.Files.Get $path)) -}}
    {{- end -}}
  {{- end -}}
  {{- $runtime := get $.Values $kind | default dict -}}
  {{- if not (kindIs "map" $runtime) -}}
    {{- fail (printf "%s must be a map keyed by filename stem" $kind) -}}
  {{- end -}}
  {{- range $stem, $document := $runtime -}}
    {{- if or (gt (len $stem) 250) (not (regexMatch "^[a-zA-Z0-9_-][a-zA-Z0-9_.-]*$" $stem)) -}}
      {{- fail (printf "%s.%s is not a valid filename stem" $kind $stem) -}}
    {{- end -}}
    {{- $content := mustToJson $document -}}
    {{- if kindIs "string" $document -}}
      {{- $content = $document -}}
      {{- $document = mustFromJson $content -}}
    {{- end -}}
    {{- if not (kindIs "map" $document) -}}
      {{- fail (printf "%s.%s must be a YAML object or JSON object string" $kind $stem) -}}
    {{- end -}}
    {{- $name := include "signoz-dashboards.safeName" (printf "%s-signoz-runtime-%s-%s" $.Release.Name $kind $stem) -}}
    {{- $_ := set $entries (printf "%s.json" $stem) (dict "name" $name "content" $content) -}}
  {{- end -}}
  {{- $_ := set $documents $kind $entries -}}
{{- end -}}
{{- $documents | toJson -}}
{{- end -}}

{{- define "signoz-dashboards.jobName" -}}
{{- include "signoz-dashboards.safeName" (printf "%s-signoz-setup" .Release.Name) -}}
{{- end -}}

{{- define "signoz-dashboards.scriptName" -}}
{{- include "signoz-dashboards.safeName" (printf "%s-dashboard-importer" .Release.Name) -}}
{{- end -}}

{{- define "signoz-dashboards.url" -}}
{{- .Values.signoz.url | default (printf "http://%s-signoz:8080" .Values.signoz.releaseName) -}}
{{- end -}}

