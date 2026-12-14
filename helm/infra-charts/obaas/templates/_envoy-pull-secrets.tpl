{{/* Copyright (c) 2026, Oracle and/or its affiliates.
     Licensed under the Universal Permissive License v1.0 as shown at http://oss.oracle.com/licenses/upl. */}}

{{/*
Envoy Gateway consumes Kubernetes LocalObjectReferences. OBaaS passes string
lists through global.imagePullSecrets for APISIX, so normalize them here.
These helpers override the names used by the upstream gateway-helm templates.
*/}}
{{- define "eg.image.pullSecrets" -}}
{{- $gateway := .Values.global.images.envoyGateway.pullSecrets -}}
{{- $deployment := .Values.deployment.envoyGateway.imagePullSecrets -}}
{{- $secrets := coalesce .Values.global.imagePullSecrets $deployment $gateway -}}
{{- include "obaas.envoyImagePullSecrets" $secrets -}}
{{- end -}}

{{- define "eg.envoyProxy.image.pullSecrets" -}}
{{- $secrets := coalesce .Values.global.imagePullSecrets .Values.global.images.envoyProxy.pullSecrets -}}
{{- include "obaas.envoyImagePullSecrets" $secrets -}}
{{- end -}}

{{- define "eg.ratelimit.image.pullSecrets" -}}
{{- $secrets := coalesce .Values.global.imagePullSecrets .Values.global.images.ratelimit.pullSecrets -}}
{{- include "obaas.envoyImagePullSecrets" $secrets -}}
{{- end -}}

{{- define "obaas.envoyImagePullSecrets" -}}
{{- if . -}}
{{- include "obaas.imagePullSecrets" (dict "local" .) -}}
{{- else -}}
imagePullSecrets: []
{{- end -}}
{{- end -}}
