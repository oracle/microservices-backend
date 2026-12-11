{{- define "signoz-dashboards.job" -}}
{{- with .context -}}
{{- $documents := include "signoz-dashboards.documents" . | fromJson -}}
apiVersion: batch/v1
kind: Job
metadata:
  name: {{ $.name }}
  namespace: {{ .Release.Namespace }}
  annotations:
    helm.sh/hook: post-install,post-upgrade
    helm.sh/hook-weight: {{ $.weight | quote }}
    helm.sh/hook-delete-policy: before-hook-creation
  labels:
    app.kubernetes.io/name: signoz-dashboards
    app.kubernetes.io/instance: {{ .Release.Name }}
spec:
  backoffLimit: {{ .Values.job.backoffLimit }}
  activeDeadlineSeconds: {{ .Values.job.activeDeadlineSeconds }}
  template:
    metadata:
      labels:
        app.kubernetes.io/name: signoz-dashboards
        app.kubernetes.io/instance: {{ .Release.Name }}
    spec:
      automountServiceAccountToken: false
      restartPolicy: Never
      {{- with $.imagePullSecrets }}
      {{- . | nindent 6 }}
      {{- end }}
      containers:
        - name: signoz-setup
          image: "{{ .Values.image.repository }}:{{ .Values.image.tag }}"
          imagePullPolicy: {{ .Values.image.pullPolicy }}
          command: [python3, -u, /scripts/import-dashboards.py]
          env:
            - name: SIGNOZ_URL
              value: {{ $.url | quote }}
            - name: SIGNOZ_IMPORT_OWNER
              value: {{ printf "%s/%s" .Release.Namespace .Release.Name | quote }}
            - name: SIGNOZ_DASHBOARD_ADOPT
              value: {{ .Values.dashboardAdopt | toJson | quote }}
          resources:
            {{- toYaml .Values.job.resources | nindent 12 }}
          volumeMounts:
            - name: importer
              mountPath: /scripts
              readOnly: true
            - name: dashboards
              mountPath: /dashboards
              readOnly: true
            - name: alerts
              mountPath: /alerts
              readOnly: true
            - name: signoz-authn
              mountPath: /signoz-authn
              readOnly: true
      volumes:
        - name: importer
          configMap:
            name: {{ include "signoz-dashboards.scriptName" . }}
        {{- range $kind, $entries := $documents }}
        - name: {{ $kind }}
          {{- if $entries }}
          projected:
            sources:
              {{- range $filename, $document := $entries }}
              - configMap:
                  name: {{ $document.name }}
                  items:
                    - key: {{ $kind | trimSuffix "s" }}.json
                      path: {{ $filename | quote }}
              {{- end }}
          {{- else }}
          emptyDir: {}
          {{- end }}
        {{- end }}
        - name: signoz-authn
          secret:
            secretName: {{ $.secretName | quote }}
{{- end -}}
{{- end -}}
