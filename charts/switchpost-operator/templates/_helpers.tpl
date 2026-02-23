{{/*
Copyright 2026 SwitchPost Authors
SPDX-License-Identifier: Apache-2.0
*/}}

{{/*
Expand the name of the chart.
*/}}
{{- define "switchpost-operator.fullname" -}}
{{- .Values.fullnameOverride | default .Release.Name }}
{{- end }}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "switchpost-operator.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels applied to every resource.
*/}}
{{- define "switchpost-operator.labels" -}}
helm.sh/chart: {{ include "switchpost-operator.chart" . }}
{{ include "switchpost-operator.selectorLabels" . }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels for the operator deployment.
*/}}
{{- define "switchpost-operator.selectorLabels" -}}
app.kubernetes.io/name: {{ include "switchpost-operator.fullname" . }}
app.kubernetes.io/part-of: switchpost-operator
{{- end }}

{{/*
ServiceAccount name.
*/}}
{{- define "switchpost-operator.serviceAccountName" -}}
{{- if .Values.serviceAccount.name -}}
{{- .Values.serviceAccount.name }}
{{- else if .Values.serviceAccount.create -}}
{{- include "switchpost-operator.fullname" . }}
{{- else -}}
default
{{- end }}
{{- end }}

{{/*
Operator container image.
*/}}
{{- define "switchpost-operator.image" -}}
{{- printf "%s:%s" .Values.image.repository (.Values.image.tag | default .Chart.AppVersion) }}
{{- end }}
