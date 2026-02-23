{{/*
Copyright 2026 SwitchPost Authors
SPDX-License-Identifier: Apache-2.0
*/}}

{{/*
Expand the name of the chart.
*/}}
{{- define "switchpost.fullname" -}}
{{- .Values.fullnameOverride | default .Release.Name }}
{{- end }}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "switchpost.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels applied to every resource.
*/}}
{{- define "switchpost.labels" -}}
helm.sh/chart: {{ include "switchpost.chart" . }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: switchpost
{{- end }}

{{/*
Selector labels — used in Deployment.spec.selector and Service.spec.selector.
Call with: include "switchpost.selectorLabels" (dict "root" . "component" "api")
*/}}
{{- define "switchpost.selectorLabels" -}}
app.kubernetes.io/name: {{ include "switchpost.fullname" .root }}
app.kubernetes.io/component: {{ include "switchpost.fullname" .root }}-{{ .component }}
{{- end }}

{{/*
ServiceAccount name.
*/}}
{{- define "switchpost.serviceAccountName" -}}
{{- if .Values.serviceAccount.name -}}
{{- .Values.serviceAccount.name }}
{{- else if .Values.serviceAccount.create -}}
{{- include "switchpost.fullname" . }}
{{- else -}}
default
{{- end }}
{{- end }}

{{/*
Main application image.
*/}}
{{- define "switchpost.image" -}}
{{- printf "%s:%s" .Values.image.repository (.Values.image.tag | default .Chart.AppVersion) }}
{{- end }}
