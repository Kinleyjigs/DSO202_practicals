{{/*
=====================================================================
File        : charts/tasktracker/templates/_helpers.tpl
Assignment  : DSO202 Assignment 4
Descriptor  : Unit III 3.2 - Helm named templates
Purpose     : Names, labels and small helpers shared by every template.
              Object names derive from the release name only ("tasktracker"
              in both environments); the namespace tells dev from staging.
=====================================================================
*/}}

{{/* Base name for every object: the release name, trimmed to the 63-char DNS limit. */}}
{{- define "tasktracker.fullname" -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/* Common labels for every object. */}}
{{- define "tasktracker.labels" -}}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version }}
app.kubernetes.io/name: {{ .Chart.Name }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: dso202-tasktracker
dso202/environment: {{ .Values.environment }}
{{- end -}}

{{/* Selector labels: stable, never change after install. Call with (dict "root" . "tier" "backend"). */}}
{{- define "tasktracker.selectorLabels" -}}
app.kubernetes.io/instance: {{ .root.Release.Name }}
tier: {{ .tier }}
{{- end -}}

{{/* C1 - full image reference built only from values. Call with .Values.<tier>.image. */}}
{{- define "tasktracker.image" -}}
{{- printf "%s:%s" .repository .tag -}}
{{- end -}}

{{/* C2 - renders a map of extra variables as container env entries. Call with .Values.<tier>.extraEnv. */}}
{{- define "tasktracker.extraEnv" -}}
{{- range $name, $value := . }}
- name: {{ $name }}
  value: {{ $value | quote }}
{{- end }}
{{- end -}}

{{/* Object names shared between templates. */}}
{{- define "tasktracker.configName" -}}{{ include "tasktracker.fullname" . }}-config{{- end -}}
{{- define "tasktracker.dbName" -}}{{ include "tasktracker.fullname" . }}-db{{- end -}}
{{- define "tasktracker.backendName" -}}{{ include "tasktracker.fullname" . }}-backend{{- end -}}
{{- define "tasktracker.frontendName" -}}{{ include "tasktracker.fullname" . }}-frontend{{- end -}}

{{/* Pod annotation that forces a rollout when the ConfigMap content changes. */}}
{{- define "tasktracker.checksums" -}}
checksum/config: {{ include (print $.Template.BasePath "/configmap.yaml") . | sha256sum }}
{{- end -}}
