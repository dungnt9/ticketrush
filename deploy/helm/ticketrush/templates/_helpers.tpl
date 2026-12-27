{{/*
Common labels applied to every resource.
*/}}
{{- define "ticketrush.labels" -}}
app.kubernetes.io/part-of: ticketrush
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ .Chart.Name }}-{{ .Chart.Version | replace "+" "_" }}
{{- end }}

{{/*
Selector labels for one component. Usage:
  {{ include "ticketrush.selectorLabels" (dict "component" "booking-api") }}
Selector labels must never change after the first install (Deployment selectors are immutable).
*/}}
{{- define "ticketrush.selectorLabels" -}}
app.kubernetes.io/name: {{ .component }}
{{- end }}

{{/*
Pod-level security context shared by all application pods.
*/}}
{{- define "ticketrush.podSecurityContext" -}}
runAsNonRoot: true
seccompProfile:
  type: RuntimeDefault
{{- end }}

{{/*
Container-level security context shared by all application containers.
*/}}
{{- define "ticketrush.containerSecurityContext" -}}
allowPrivilegeEscalation: false
# Trivy KSV-0014: an attacker cannot drop tools into the image; writable paths are explicit emptyDirs.
readOnlyRootFilesystem: true
capabilities:
  drop:
    - ALL
{{- end }}
