{{/*
Copyright 2026 SwitchPost Authors
SPDX-License-Identifier: Apache-2.0
*/}}

{{/*
Expand the name of the chart.
*/}}
{{- define "switchpost-dashboard.fullname" -}}
{{- .Values.fullnameOverride | default .Release.Name }}
{{- end }}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "switchpost-dashboard.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels applied to every resource.
*/}}
{{- define "switchpost-dashboard.labels" -}}
helm.sh/chart: {{ include "switchpost-dashboard.chart" . }}
{{ include "switchpost-dashboard.selectorLabels" . }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: switchpost
{{- end }}

{{/*
Selector labels.
*/}}
{{- define "switchpost-dashboard.selectorLabels" -}}
app.kubernetes.io/name: {{ include "switchpost-dashboard.fullname" . }}
{{- end }}

{{/*
ServiceAccount name.
*/}}
{{- define "switchpost-dashboard.serviceAccountName" -}}
{{- if .Values.serviceAccount.name -}}
{{- .Values.serviceAccount.name }}
{{- else if .Values.serviceAccount.create -}}
{{- include "switchpost-dashboard.fullname" . }}
{{- else -}}
default
{{- end }}
{{- end }}

{{/*
Container image.
*/}}
{{- define "switchpost-dashboard.image" -}}
{{- printf "%s:%s" .Values.image.repository (.Values.image.tag | default .Chart.AppVersion) }}
{{- end }}
