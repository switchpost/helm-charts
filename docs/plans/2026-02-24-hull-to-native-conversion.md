# Hull-to-Native Helm Chart Conversion — Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Convert both `switchpost` and `switchpost-operator` Helm charts from Hull library dependency to standard native Helm templates with comprehensive helm-unittest tests.

**Architecture:** Each Hull `values.yaml` object declaration becomes a standalone Go template file. A shared `_helpers.tpl` provides naming, labeling, and image helpers. The user-facing `values.yaml` interface stays identical (minus the `hull:` section). The `envFrom` map-of-objects pattern is replaced with `extraEnvFrom` list.

**Tech Stack:** Helm 3, Go templates, helm-unittest plugin

**Design doc:** `docs/plans/2026-02-24-hull-to-native-conversion-design.md`

---

## Task 1: Setup

**Step 1: Create feature branch**

```bash
cd /Users/sethyates/switchpost/helm-charts
git checkout -b feat/native-templates main
```

**Step 2: Install helm-unittest plugin**

```bash
helm plugin install https://github.com/helm-unittest/helm-unittest
```

Expected: Plugin installed successfully (or already installed).

**Step 3: Commit**

No files changed yet — proceed to Task 2.

---

## Task 2: switchpost chart — Remove Hull, write `_helpers.tpl`, update `values.yaml`

**Files:**
- Delete: `charts/switchpost/Chart.lock`
- Delete: `charts/switchpost/charts/` (entire directory)
- Delete: `charts/switchpost/templates/hull.yaml`
- Modify: `charts/switchpost/Chart.yaml`
- Create: `charts/switchpost/templates/_helpers.tpl`
- Modify: `charts/switchpost/values.yaml`

**Step 1: Remove Hull artifacts**

Delete `charts/switchpost/Chart.lock`, `charts/switchpost/charts/` directory, and `charts/switchpost/templates/hull.yaml`.

**Step 2: Edit `Chart.yaml` — remove Hull dependency**

Remove the `dependencies:` section entirely from `charts/switchpost/Chart.yaml`. Keep everything else (apiVersion, name, description, type, version, appVersion, keywords, etc.).

**Step 3: Write `charts/switchpost/templates/_helpers.tpl`**

```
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

{{/*
Dashboard image.
*/}}
{{- define "switchpost.dashboardImage" -}}
{{- printf "%s:%s" .Values.dashboardImage.repository (.Values.dashboardImage.tag | default .Chart.AppVersion) }}
{{- end }}
```

**Step 4: Update `charts/switchpost/values.yaml`**

Make these changes to the existing values.yaml:

1. Remove the `envFrom:` block (lines 307-311) and replace with:
```yaml
## Extra envFrom entries mounted into ALL containers.
## The chart always injects the config ConfigMap automatically.
## Add your secrets here.
##
## Example:
##   extraEnvFrom:
##     - secretRef:
##         name: switchpost-postgres   # must contain SWITCHPOST_POSTGRES__DSN
##     - secretRef:
##         name: switchpost-auth       # SWITCHPOST_AUTH__ADMIN_KEY, JWT_SECRET
extraEnvFrom: []
```

2. Remove the entire `hull:` section (from `hull:` on line 319 through end of file, line 1046).

3. Update the file header comment: change `Hull-based` to just remove that mention.

**Step 5: Run helm lint**

```bash
helm lint charts/switchpost/
```

Expected: Lint passes (templates dir may be mostly empty but that's OK — we'll add templates next).

**Step 6: Commit**

```bash
git add -A charts/switchpost/
git commit -m "refactor(switchpost): remove Hull dependency and prepare for native templates"
```

---

## Task 3: switchpost chart — ConfigMap template + test

**Files:**
- Create: `charts/switchpost/templates/configmap.yaml`
- Create: `charts/switchpost/tests/configmap_test.yaml`

**Step 1: Write the test `charts/switchpost/tests/configmap_test.yaml`**

```yaml
suite: configmap
templates:
  - templates/configmap.yaml
release:
  name: switchpost
  namespace: default
tests:
  - it: should render with defaults
    asserts:
      - isKind:
          of: ConfigMap
      - equal:
          path: metadata.name
          value: switchpost-config
      - equal:
          path: metadata.annotations["helm.sh/hook"]
          value: pre-install,pre-upgrade
      - equal:
          path: metadata.annotations["helm.sh/hook-weight"]
          value: "-10"
      - equal:
          path: metadata.annotations["helm.sh/hook-delete-policy"]
          value: before-hook-creation

  - it: should contain all SWITCHPOST env vars
    asserts:
      - equal:
          path: data.SWITCHPOST_SERVICE__HTTP_PORT
          value: "8080"
      - equal:
          path: data.SWITCHPOST_SERVICE__METRICS_PORT
          value: "9090"
      - equal:
          path: data.SWITCHPOST_ADAPTERS__QUEUE
          value: postgres
      - equal:
          path: data.SWITCHPOST_ADAPTERS__RESULT_STORE
          value: postgres
      - equal:
          path: data.SWITCHPOST_ADAPTERS__LOCK
          value: postgres
      - equal:
          path: data.SWITCHPOST_ADAPTERS__CONCURRENCY
          value: postgres
      - equal:
          path: data.SWITCHPOST_ADAPTERS__RATE_LIMITER
          value: memory
      - equal:
          path: data.SWITCHPOST_ADAPTERS__RUN_EVENT_BUS
          value: postgres
      - equal:
          path: data.SWITCHPOST_ADAPTERS__SECRET_MANAGER
          value: local
      - equal:
          path: data.SWITCHPOST_ADAPTERS__NOTIFIER
          value: webhook

  - it: should propagate postgres pool settings
    set:
      postgres:
        maxConns: 50
        minConns: 10
        migrateOnStart: true
    asserts:
      - equal:
          path: data.SWITCHPOST_POSTGRES__MAX_CONNS
          value: "50"
      - equal:
          path: data.SWITCHPOST_POSTGRES__MIN_CONNS
          value: "10"
      - equal:
          path: data.SWITCHPOST_POSTGRES__MIGRATE_ON_START
          value: "true"

  - it: should propagate runner settings
    set:
      runner:
        workerConcurrency: 10
        watchdogInterval: 60s
        purgeInterval: 2h
    asserts:
      - equal:
          path: data.SWITCHPOST_RUNNER__WORKER_CONCURRENCY
          value: "10"
      - equal:
          path: data.SWITCHPOST_RUNNER__WATCHDOG_INTERVAL
          value: 60s
      - equal:
          path: data.SWITCHPOST_RUNNER__PURGE_INTERVAL
          value: 2h

  - it: should propagate telemetry settings
    set:
      telemetry:
        tracingEnabled: true
        tracingExporter: jaeger
        tracingEndpoint: "http://jaeger:4317"
        samplingRate: 0.5
    asserts:
      - equal:
          path: data.SWITCHPOST_TELEMETRY__TRACING_ENABLED
          value: "true"
      - equal:
          path: data.SWITCHPOST_TELEMETRY__TRACING_EXPORTER
          value: jaeger
      - equal:
          path: data.SWITCHPOST_TELEMETRY__TRACING_ENDPOINT
          value: "http://jaeger:4317"
      - equal:
          path: data.SWITCHPOST_TELEMETRY__SAMPLING_RATE
          value: "0.5"

  - it: should propagate CORS allowed origins
    set:
      api:
        cors:
          allowedOrigins:
            - "https://app.example.com"
            - "https://admin.example.com"
    asserts:
      - equal:
          path: data.SWITCHPOST_API__CORS_ALLOWED_ORIGINS
          value: "https://app.example.com,https://admin.example.com"

  - it: should have standard labels
    asserts:
      - equal:
          path: metadata.labels["app.kubernetes.io/part-of"]
          value: switchpost
      - equal:
          path: metadata.labels["app.kubernetes.io/managed-by"]
          value: Helm

  - it: should respect fullnameOverride
    set:
      fullnameOverride: myapp
    asserts:
      - equal:
          path: metadata.name
          value: myapp-config
```

**Step 2: Write the template `charts/switchpost/templates/configmap.yaml`**

```yaml
{{/*
Copyright 2026 SwitchPost Authors
SPDX-License-Identifier: Apache-2.0
*/}}
{{- $fullname := include "switchpost.fullname" . -}}
apiVersion: v1
kind: ConfigMap
metadata:
  name: {{ $fullname }}-config
  namespace: {{ .Release.Namespace }}
  labels:
    {{- include "switchpost.labels" . | nindent 4 }}
  annotations:
    "helm.sh/hook": pre-install,pre-upgrade
    "helm.sh/hook-weight": "-10"
    "helm.sh/hook-delete-policy": before-hook-creation
data:
  SWITCHPOST_SERVICE__HTTP_PORT: "8080"
  SWITCHPOST_SERVICE__METRICS_PORT: "9090"
  SWITCHPOST_ADAPTERS__QUEUE: {{ .Values.adapters.queue | quote }}
  SWITCHPOST_ADAPTERS__RESULT_STORE: {{ .Values.adapters.resultStore | quote }}
  SWITCHPOST_ADAPTERS__LOCK: {{ .Values.adapters.lock | quote }}
  SWITCHPOST_ADAPTERS__CONCURRENCY: {{ .Values.adapters.concurrency | quote }}
  SWITCHPOST_ADAPTERS__RATE_LIMITER: {{ .Values.adapters.rateLimiter | quote }}
  SWITCHPOST_ADAPTERS__RUN_EVENT_BUS: {{ .Values.adapters.runEventBus | quote }}
  SWITCHPOST_ADAPTERS__SECRET_MANAGER: {{ .Values.adapters.secretManager | quote }}
  SWITCHPOST_ADAPTERS__NOTIFIER: {{ .Values.adapters.notifier | quote }}
  SWITCHPOST_POSTGRES__MAX_CONNS: {{ .Values.postgres.maxConns | toString | quote }}
  SWITCHPOST_POSTGRES__MIN_CONNS: {{ .Values.postgres.minConns | toString | quote }}
  SWITCHPOST_POSTGRES__MIGRATE_ON_START: {{ .Values.postgres.migrateOnStart | toString | quote }}
  SWITCHPOST_RUNNER__WORKER_CONCURRENCY: {{ .Values.runner.workerConcurrency | toString | quote }}
  SWITCHPOST_RUNNER__WATCHDOG_INTERVAL: {{ .Values.runner.watchdogInterval | quote }}
  SWITCHPOST_RUNNER__PURGE_INTERVAL: {{ .Values.runner.purgeInterval | quote }}
  SWITCHPOST_SCHEDULER__CRON_POLL_INTERVAL: {{ .Values.scheduler.cronPollInterval | quote }}
  SWITCHPOST_TELEMETRY__TRACING_ENABLED: {{ .Values.telemetry.tracingEnabled | toString | quote }}
  SWITCHPOST_TELEMETRY__TRACING_EXPORTER: {{ .Values.telemetry.tracingExporter | quote }}
  SWITCHPOST_TELEMETRY__TRACING_ENDPOINT: {{ .Values.telemetry.tracingEndpoint | quote }}
  SWITCHPOST_TELEMETRY__SAMPLING_RATE: {{ .Values.telemetry.samplingRate | toString | quote }}
  SWITCHPOST_API__CORS_ALLOWED_ORIGINS: {{ join "," .Values.api.cors.allowedOrigins | quote }}
```

**Step 3: Run test**

```bash
helm unittest charts/switchpost/ -f 'tests/configmap_test.yaml'
```

Expected: All tests pass.

**Step 4: Commit**

```bash
git add charts/switchpost/templates/configmap.yaml charts/switchpost/tests/configmap_test.yaml
git commit -m "feat(switchpost): add native ConfigMap template and tests"
```

---

## Task 4: switchpost chart — ServiceAccount + RBAC template + test

**Files:**
- Create: `charts/switchpost/templates/serviceaccount.yaml`
- Create: `charts/switchpost/tests/serviceaccount_test.yaml`

**Step 1: Write the test `charts/switchpost/tests/serviceaccount_test.yaml`**

```yaml
suite: serviceaccount
templates:
  - templates/serviceaccount.yaml
release:
  name: switchpost
  namespace: default
tests:
  - it: should render SA, Role, and RoleBinding by default
    asserts:
      - hasDocuments:
          count: 3

  - it: should create ServiceAccount with correct name
    documentIndex: 0
    asserts:
      - isKind:
          of: ServiceAccount
      - equal:
          path: metadata.name
          value: switchpost

  - it: should create Role with empty rules
    documentIndex: 1
    asserts:
      - isKind:
          of: Role
      - equal:
          path: metadata.name
          value: switchpost
      - equal:
          path: rules
          value: []

  - it: should create RoleBinding referencing SA and Role
    documentIndex: 2
    asserts:
      - isKind:
          of: RoleBinding
      - equal:
          path: metadata.name
          value: switchpost
      - equal:
          path: roleRef.kind
          value: Role
      - equal:
          path: roleRef.name
          value: switchpost
      - equal:
          path: subjects[0].kind
          value: ServiceAccount
      - equal:
          path: subjects[0].name
          value: switchpost

  - it: should not render when serviceAccount.create is false
    set:
      serviceAccount:
        create: false
    asserts:
      - hasDocuments:
          count: 0

  - it: should use custom name when set
    set:
      serviceAccount:
        create: true
        name: custom-sa
    asserts:
      - documentIndex: 0
        equal:
          path: metadata.name
          value: custom-sa
      - documentIndex: 2
        equal:
          path: subjects[0].name
          value: custom-sa

  - it: should apply SA annotations
    set:
      serviceAccount:
        create: true
        annotations:
          eks.amazonaws.com/role-arn: "arn:aws:iam::role/switchpost"
    documentIndex: 0
    asserts:
      - equal:
          path: metadata.annotations["eks.amazonaws.com/role-arn"]
          value: "arn:aws:iam::role/switchpost"

  - it: should have standard labels on all resources
    documentIndex: 0
    asserts:
      - equal:
          path: metadata.labels["app.kubernetes.io/part-of"]
          value: switchpost
      - equal:
          path: metadata.labels["app.kubernetes.io/managed-by"]
          value: Helm
```

**Step 2: Write the template `charts/switchpost/templates/serviceaccount.yaml`**

```yaml
{{/*
Copyright 2026 SwitchPost Authors
SPDX-License-Identifier: Apache-2.0
*/}}
{{- if .Values.serviceAccount.create }}
{{- $fullname := include "switchpost.fullname" . -}}
{{- $saName := include "switchpost.serviceAccountName" . -}}
apiVersion: v1
kind: ServiceAccount
metadata:
  name: {{ $saName }}
  namespace: {{ .Release.Namespace }}
  labels:
    {{- include "switchpost.labels" . | nindent 4 }}
  {{- with .Values.serviceAccount.annotations }}
  annotations:
    {{- toYaml . | nindent 4 }}
  {{- end }}
---
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: {{ $fullname }}
  namespace: {{ .Release.Namespace }}
  labels:
    {{- include "switchpost.labels" . | nindent 4 }}
rules: []
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: {{ $fullname }}
  namespace: {{ .Release.Namespace }}
  labels:
    {{- include "switchpost.labels" . | nindent 4 }}
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: {{ $fullname }}
subjects:
  - kind: ServiceAccount
    name: {{ $saName }}
    namespace: {{ .Release.Namespace }}
{{- end }}
```

**Step 3: Run test**

```bash
helm unittest charts/switchpost/ -f 'tests/serviceaccount_test.yaml'
```

**Step 4: Commit**

```bash
git add charts/switchpost/templates/serviceaccount.yaml charts/switchpost/tests/serviceaccount_test.yaml
git commit -m "feat(switchpost): add native ServiceAccount/RBAC templates and tests"
```

---

## Task 5: switchpost chart — All Deployment templates + tests

**Files:**
- Create: `charts/switchpost/templates/deployment-api.yaml`
- Create: `charts/switchpost/templates/deployment-runner.yaml`
- Create: `charts/switchpost/templates/deployment-scheduler.yaml`
- Create: `charts/switchpost/templates/deployment-dashboard.yaml`
- Create: `charts/switchpost/tests/deployment-api_test.yaml`
- Create: `charts/switchpost/tests/deployment-runner_test.yaml`
- Create: `charts/switchpost/tests/deployment-scheduler_test.yaml`
- Create: `charts/switchpost/tests/deployment-dashboard_test.yaml`

### Deployment pattern

All four deployments follow the same structure. Here is the full API deployment as the reference pattern; runner, scheduler, and dashboard vary only in the fields noted after.

**Step 1: Write `charts/switchpost/templates/deployment-api.yaml`**

```yaml
{{/*
Copyright 2026 SwitchPost Authors
SPDX-License-Identifier: Apache-2.0
*/}}
{{- if .Values.api.enabled }}
{{- $fullname := include "switchpost.fullname" . -}}
apiVersion: apps/v1
kind: Deployment
metadata:
  name: {{ $fullname }}-api
  namespace: {{ .Release.Namespace }}
  labels:
    {{- include "switchpost.labels" . | nindent 4 }}
    app.kubernetes.io/component: {{ $fullname }}-api
spec:
  replicas: {{ if .Values.api.autoscaling.enabled }}{{ .Values.api.autoscaling.minReplicas }}{{ else }}{{ .Values.api.replicas }}{{ end }}
  selector:
    matchLabels:
      {{- include "switchpost.selectorLabels" (dict "root" . "component" "api") | nindent 6 }}
  template:
    metadata:
      labels:
        {{- include "switchpost.labels" . | nindent 8 }}
        {{- include "switchpost.selectorLabels" (dict "root" . "component" "api") | nindent 8 }}
        {{- with .Values.podLabels }}
        {{- toYaml . | nindent 8 }}
        {{- end }}
      {{- with .Values.podAnnotations }}
      annotations:
        {{- toYaml . | nindent 8 }}
      {{- end }}
    spec:
      serviceAccountName: {{ include "switchpost.serviceAccountName" . }}
      {{- with .Values.imagePullSecrets }}
      imagePullSecrets:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      securityContext:
        {{- toYaml .Values.podSecurityContext | nindent 8 }}
      volumes:
        - name: tmp
          emptyDir: {}
      containers:
        - name: api
          image: {{ include "switchpost.image" . }}
          imagePullPolicy: {{ .Values.image.pullPolicy }}
          args:
            - serve
            - --service=api
          ports:
            - name: http
              containerPort: 8080
              protocol: TCP
            - name: metrics
              containerPort: 9090
              protocol: TCP
          envFrom:
            - configMapRef:
                name: {{ $fullname }}-config
            {{- range .Values.extraEnvFrom }}
            - {{- toYaml . | nindent 14 }}
            {{- end }}
          env:
            - name: SWITCHPOST_SERVICE__NAME
              value: api
          resources:
            {{- toYaml .Values.api.resources | nindent 12 }}
          securityContext:
            {{- toYaml .Values.containerSecurityContext | nindent 12 }}
          startupProbe:
            {{- toYaml .Values.startupProbe | nindent 12 }}
          livenessProbe:
            {{- toYaml .Values.livenessProbe | nindent 12 }}
          readinessProbe:
            {{- toYaml .Values.readinessProbe | nindent 12 }}
          volumeMounts:
            - name: tmp
              mountPath: /tmp
      {{- with .Values.api.nodeSelector }}
      nodeSelector:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      {{- with .Values.api.tolerations }}
      tolerations:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      {{- with .Values.api.affinity }}
      affinity:
        {{- toYaml . | nindent 8 }}
      {{- end }}
{{- end }}
```

**Step 2: Write `charts/switchpost/templates/deployment-runner.yaml`**

Same structure as API with these differences:
- Guard: `{{- if .Values.runner.enabled }}`
- Name: `{{ $fullname }}-runner`
- Component: `runner` (in selectorLabels and labels)
- Container name: `runner`
- Args: `serve`, `--service=runner`
- Ports: only `metrics` (9090) — no `http` port
- Replicas: `{{ if .Values.runner.autoscaling.enabled }}{{ .Values.runner.autoscaling.minReplicas }}{{ else }}{{ .Values.runner.replicas }}{{ end }}`
- Resources: `.Values.runner.resources`
- env SWITCHPOST_SERVICE__NAME: `runner`
- Add `terminationGracePeriodSeconds: {{ .Values.runner.terminationGracePeriodSeconds }}` in pod spec
- nodeSelector/tolerations/affinity from `.Values.runner.*`

**Step 3: Write `charts/switchpost/templates/deployment-scheduler.yaml`**

Same as runner with these differences:
- Guard: `{{- if .Values.scheduler.enabled }}`
- Name: `{{ $fullname }}-scheduler`
- Component: `scheduler`
- Container name: `scheduler`
- Args: `serve`, `--service=scheduler`
- Replicas: `{{ .Values.scheduler.replicas }}` (no autoscaling)
- Resources: `.Values.scheduler.resources`
- env SWITCHPOST_SERVICE__NAME: `scheduler`
- No `terminationGracePeriodSeconds` override
- nodeSelector/tolerations/affinity from `.Values.scheduler.*`

**Step 4: Write `charts/switchpost/templates/deployment-dashboard.yaml`**

Differs more significantly:
- Guard: `{{- if .Values.dashboard.enabled }}`
- Name: `{{ $fullname }}-dashboard`
- Component: `dashboard`
- Container name: `dashboard`
- Image: `{{ include "switchpost.dashboardImage" . }}` and `imagePullPolicy: {{ .Values.dashboardImage.pullPolicy }}`
- No `args`
- Ports: only `http` (3000) — no `metrics` port
- No `envFrom` (no configmap/secrets needed)
- env: single `SWITCHPOST_API_URL` with value `{{ if .Values.dashboard.apiUrl }}{{ .Values.dashboard.apiUrl }}{{ else }}http://{{ $fullname }}-api{{ end }}`
- Resources: `.Values.dashboard.resources`
- Own probes (not the shared ones): startupProbe httpGet path `/` port `http` failureThreshold 15 periodSeconds 2; livenessProbe httpGet path `/` port `http` periodSeconds 15 timeoutSeconds 5 failureThreshold 3; readinessProbe httpGet path `/` port `http` periodSeconds 10 timeoutSeconds 5 failureThreshold 3
- Replicas: `{{ .Values.dashboard.replicas }}` (no autoscaling)
- nodeSelector/tolerations/affinity from `.Values.dashboard.*`

**Step 5: Write tests**

Write `charts/switchpost/tests/deployment-api_test.yaml`:

```yaml
suite: deployment-api
templates:
  - templates/deployment-api.yaml
release:
  name: switchpost
  namespace: default
chart:
  appVersion: "1.0.0"
tests:
  - it: should render with defaults
    asserts:
      - isKind:
          of: Deployment
      - equal:
          path: metadata.name
          value: switchpost-api
      - equal:
          path: spec.replicas
          value: 2

  - it: should use autoscaling minReplicas when enabled
    set:
      api.autoscaling.enabled: true
      api.autoscaling.minReplicas: 3
    asserts:
      - equal:
          path: spec.replicas
          value: 3

  - it: should use static replicas when autoscaling disabled
    set:
      api.autoscaling.enabled: false
      api.replicas: 5
    asserts:
      - equal:
          path: spec.replicas
          value: 5

  - it: should not render when api.enabled is false
    set:
      api.enabled: false
    asserts:
      - hasDocuments:
          count: 0

  - it: should set correct container args
    asserts:
      - equal:
          path: spec.template.spec.containers[0].args
          value:
            - serve
            - --service=api

  - it: should have http and metrics ports
    asserts:
      - equal:
          path: spec.template.spec.containers[0].ports[0]
          value:
            name: http
            containerPort: 8080
            protocol: TCP
      - equal:
          path: spec.template.spec.containers[0].ports[1]
          value:
            name: metrics
            containerPort: 9090
            protocol: TCP

  - it: should set SWITCHPOST_SERVICE__NAME env var
    asserts:
      - equal:
          path: spec.template.spec.containers[0].env[0]
          value:
            name: SWITCHPOST_SERVICE__NAME
            value: api

  - it: should inject configmap envFrom
    asserts:
      - equal:
          path: spec.template.spec.containers[0].envFrom[0].configMapRef.name
          value: switchpost-config

  - it: should inject extraEnvFrom secrets
    set:
      extraEnvFrom:
        - secretRef:
            name: switchpost-postgres
        - secretRef:
            name: switchpost-auth
    asserts:
      - equal:
          path: spec.template.spec.containers[0].envFrom[1].secretRef.name
          value: switchpost-postgres
      - equal:
          path: spec.template.spec.containers[0].envFrom[2].secretRef.name
          value: switchpost-auth

  - it: should mount tmp emptyDir volume
    asserts:
      - contains:
          path: spec.template.spec.volumes
          content:
            name: tmp
            emptyDir: {}
      - contains:
          path: spec.template.spec.containers[0].volumeMounts
          content:
            name: tmp
            mountPath: /tmp

  - it: should apply resources
    set:
      api.resources:
        requests:
          cpu: 500m
          memory: 512Mi
        limits:
          memory: 1Gi
    asserts:
      - equal:
          path: spec.template.spec.containers[0].resources.requests.cpu
          value: 500m
      - equal:
          path: spec.template.spec.containers[0].resources.limits.memory
          value: 1Gi

  - it: should apply podSecurityContext
    asserts:
      - equal:
          path: spec.template.spec.securityContext.runAsNonRoot
          value: true
      - equal:
          path: spec.template.spec.securityContext.runAsUser
          value: 1000

  - it: should apply containerSecurityContext
    asserts:
      - equal:
          path: spec.template.spec.containers[0].securityContext.readOnlyRootFilesystem
          value: true
      - equal:
          path: spec.template.spec.containers[0].securityContext.allowPrivilegeEscalation
          value: false

  - it: should set serviceAccountName
    asserts:
      - equal:
          path: spec.template.spec.serviceAccountName
          value: switchpost

  - it: should use custom serviceAccountName
    set:
      serviceAccount.name: custom-sa
    asserts:
      - equal:
          path: spec.template.spec.serviceAccountName
          value: custom-sa

  - it: should set selector labels
    asserts:
      - equal:
          path: spec.selector.matchLabels["app.kubernetes.io/name"]
          value: switchpost
      - equal:
          path: spec.selector.matchLabels["app.kubernetes.io/component"]
          value: switchpost-api

  - it: should apply nodeSelector
    set:
      api.nodeSelector:
        disktype: ssd
    asserts:
      - equal:
          path: spec.template.spec.nodeSelector.disktype
          value: ssd

  - it: should apply tolerations
    set:
      api.tolerations:
        - key: "key1"
          operator: "Equal"
          value: "value1"
          effect: "NoSchedule"
    asserts:
      - equal:
          path: spec.template.spec.tolerations[0].key
          value: key1

  - it: should apply affinity
    set:
      api.affinity:
        nodeAffinity:
          requiredDuringSchedulingIgnoredDuringExecution:
            nodeSelectorTerms:
              - matchExpressions:
                  - key: topology.kubernetes.io/zone
                    operator: In
                    values:
                      - us-east-1a
    asserts:
      - exists:
          path: spec.template.spec.affinity.nodeAffinity

  - it: should apply pod annotations
    set:
      podAnnotations:
        prometheus.io/scrape: "true"
    asserts:
      - equal:
          path: spec.template.metadata.annotations["prometheus.io/scrape"]
          value: "true"

  - it: should apply pod labels
    set:
      podLabels:
        custom-label: custom-value
    asserts:
      - equal:
          path: spec.template.metadata.labels.custom-label
          value: custom-value

  - it: should have standard labels
    asserts:
      - equal:
          path: metadata.labels["app.kubernetes.io/part-of"]
          value: switchpost
      - equal:
          path: metadata.labels["app.kubernetes.io/component"]
          value: switchpost-api

  - it: should apply imagePullSecrets
    set:
      imagePullSecrets:
        - name: my-registry-secret
    asserts:
      - equal:
          path: spec.template.spec.imagePullSecrets[0].name
          value: my-registry-secret

  - it: should use chart appVersion for image tag when not set
    asserts:
      - equal:
          path: spec.template.spec.containers[0].image
          value: "switchpost/switchpost:1.0.0"

  - it: should use custom image tag when set
    set:
      image.tag: "2.0.0"
    asserts:
      - equal:
          path: spec.template.spec.containers[0].image
          value: "switchpost/switchpost:2.0.0"
```

Write `charts/switchpost/tests/deployment-runner_test.yaml` — same pattern as API test with:
- Template: `templates/deployment-runner.yaml`
- Name assertions: `switchpost-runner`
- Component: `runner`
- Args: `[serve, --service=runner]`
- Ports: only `metrics` (9090)
- env SWITCHPOST_SERVICE__NAME: `runner`
- Test `terminationGracePeriodSeconds` defaults to 300 and is configurable
- Test `runner.enabled: false` produces 0 documents
- Test runner.autoscaling.enabled uses runner.autoscaling.minReplicas

Write `charts/switchpost/tests/deployment-scheduler_test.yaml` — same pattern:
- Template: `templates/deployment-scheduler.yaml`
- Name: `switchpost-scheduler`
- Component: `scheduler`
- Args: `[serve, --service=scheduler]`
- Ports: only `metrics` (9090)
- env SWITCHPOST_SERVICE__NAME: `scheduler`
- Test `scheduler.enabled: false` produces 0 documents
- Replicas always `scheduler.replicas` (no autoscaling logic)

Write `charts/switchpost/tests/deployment-dashboard_test.yaml` — different pattern:
- Template: `templates/deployment-dashboard.yaml`
- Name: `switchpost-dashboard`
- Component: `dashboard`
- Default: 0 documents (dashboard.enabled defaults false)
- When `dashboard.enabled: true`: renders with dashboardImage, port 3000, SWITCHPOST_API_URL env
- Test SWITCHPOST_API_URL defaults to `http://switchpost-api`
- Test SWITCHPOST_API_URL uses custom value when dashboard.apiUrl set
- No envFrom (no configmap)
- Own probes (path `/`, port `http`)

**Step 6: Run tests**

```bash
helm unittest charts/switchpost/ -f 'tests/deployment-*_test.yaml'
```

**Step 7: Commit**

```bash
git add charts/switchpost/templates/deployment-*.yaml charts/switchpost/tests/deployment-*_test.yaml
git commit -m "feat(switchpost): add native Deployment templates and tests"
```

---

## Task 6: switchpost chart — Service templates + tests

**Files:**
- Create: `charts/switchpost/templates/service-api.yaml`
- Create: `charts/switchpost/templates/service-runner.yaml`
- Create: `charts/switchpost/templates/service-scheduler.yaml`
- Create: `charts/switchpost/templates/service-dashboard.yaml`
- Create: `charts/switchpost/tests/service_test.yaml`

**Step 1: Write `charts/switchpost/templates/service-api.yaml`**

```yaml
{{/*
Copyright 2026 SwitchPost Authors
SPDX-License-Identifier: Apache-2.0
*/}}
{{- if .Values.api.enabled }}
{{- $fullname := include "switchpost.fullname" . -}}
apiVersion: v1
kind: Service
metadata:
  name: {{ $fullname }}-api
  namespace: {{ .Release.Namespace }}
  labels:
    {{- include "switchpost.labels" . | nindent 4 }}
    app.kubernetes.io/component: {{ $fullname }}-api
spec:
  type: {{ .Values.api.service.type }}
  selector:
    {{- include "switchpost.selectorLabels" (dict "root" . "component" "api") | nindent 4 }}
  ports:
    - name: http
      port: {{ .Values.api.service.port }}
      targetPort: 8080
      protocol: TCP
    - name: metrics
      port: 9090
      targetPort: 9090
      protocol: TCP
{{- end }}
```

**Step 2:** Write `service-runner.yaml`, `service-scheduler.yaml`, `service-dashboard.yaml`

Runner and scheduler: ClusterIP, metrics-only port (9090). Dashboard: type from `.Values.dashboard.service.type`, port from `.Values.dashboard.service.port`, targetPort 3000, name `http`.

**Step 3: Write `charts/switchpost/tests/service_test.yaml`**

Test all four services: correct names, ports, selectors, type, enable/disable toggles.

**Step 4: Run tests and commit**

```bash
helm unittest charts/switchpost/ -f 'tests/service_test.yaml'
git add charts/switchpost/templates/service-*.yaml charts/switchpost/tests/service_test.yaml
git commit -m "feat(switchpost): add native Service templates and tests"
```

---

## Task 7: switchpost chart — Ingress templates + tests

**Files:**
- Create: `charts/switchpost/templates/ingress-api.yaml`
- Create: `charts/switchpost/templates/ingress-dashboard.yaml`
- Create: `charts/switchpost/tests/ingress_test.yaml`

**Step 1: Write `charts/switchpost/templates/ingress-api.yaml`**

```yaml
{{/*
Copyright 2026 SwitchPost Authors
SPDX-License-Identifier: Apache-2.0
*/}}
{{- if and .Values.api.enabled .Values.api.ingress.enabled }}
{{- $fullname := include "switchpost.fullname" . -}}
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: {{ $fullname }}-api
  namespace: {{ .Release.Namespace }}
  labels:
    {{- include "switchpost.labels" . | nindent 4 }}
    app.kubernetes.io/component: {{ $fullname }}-api
  {{- with .Values.api.ingress.annotations }}
  annotations:
    {{- toYaml . | nindent 4 }}
  {{- end }}
spec:
  {{- if .Values.api.ingress.className }}
  ingressClassName: {{ .Values.api.ingress.className }}
  {{- end }}
  rules:
    - host: {{ .Values.api.ingress.host | quote }}
      http:
        paths:
          - path: {{ .Values.api.ingress.path }}
            pathType: {{ .Values.api.ingress.pathType }}
            backend:
              service:
                name: {{ $fullname }}-api
                port:
                  name: http
  {{- if .Values.api.ingress.tls.enabled }}
  tls:
    - secretName: {{ .Values.api.ingress.tls.secretName }}
      hosts:
        {{- if .Values.api.ingress.tls.hosts }}
        {{- toYaml .Values.api.ingress.tls.hosts | nindent 8 }}
        {{- else }}
        - {{ .Values.api.ingress.host | quote }}
        {{- end }}
  {{- end }}
{{- end }}
```

**Step 2:** Write `ingress-dashboard.yaml` — same pattern using `dashboard.*` values, backend port `http`, targetPort references `switchpost-dashboard` service.

**Step 3:** Write tests covering: not rendered by default (both disabled), rendered when both enabled, correct host/path/backend, TLS section, annotations, className.

**Step 4: Run tests and commit**

```bash
helm unittest charts/switchpost/ -f 'tests/ingress_test.yaml'
git add charts/switchpost/templates/ingress-*.yaml charts/switchpost/tests/ingress_test.yaml
git commit -m "feat(switchpost): add native Ingress templates and tests"
```

---

## Task 8: switchpost chart — HPA + PDB templates + tests

**Files:**
- Create: `charts/switchpost/templates/hpa-api.yaml`
- Create: `charts/switchpost/templates/hpa-runner.yaml`
- Create: `charts/switchpost/templates/pdb-api.yaml`
- Create: `charts/switchpost/templates/pdb-runner.yaml`
- Create: `charts/switchpost/tests/hpa_test.yaml`
- Create: `charts/switchpost/tests/pdb_test.yaml`

**Step 1: Write `charts/switchpost/templates/hpa-api.yaml`**

```yaml
{{/*
Copyright 2026 SwitchPost Authors
SPDX-License-Identifier: Apache-2.0
*/}}
{{- if and .Values.api.enabled .Values.api.autoscaling.enabled }}
{{- $fullname := include "switchpost.fullname" . -}}
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: {{ $fullname }}-api
  namespace: {{ .Release.Namespace }}
  labels:
    {{- include "switchpost.labels" . | nindent 4 }}
    app.kubernetes.io/component: {{ $fullname }}-api
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: {{ $fullname }}-api
  minReplicas: {{ .Values.api.autoscaling.minReplicas }}
  maxReplicas: {{ .Values.api.autoscaling.maxReplicas }}
  metrics:
    - type: Resource
      resource:
        name: cpu
        target:
          type: Utilization
          averageUtilization: {{ .Values.api.autoscaling.targetCPUUtilization }}
{{- end }}
```

**Step 2:** Write `hpa-runner.yaml` — same pattern with `runner.*` values. Guard: `{{- if and .Values.runner.enabled .Values.runner.autoscaling.enabled }}`.

**Step 3: Write `charts/switchpost/templates/pdb-api.yaml`**

```yaml
{{/*
Copyright 2026 SwitchPost Authors
SPDX-License-Identifier: Apache-2.0
*/}}
{{- if and .Values.api.enabled .Values.pdb.api.enabled }}
{{- $fullname := include "switchpost.fullname" . -}}
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: {{ $fullname }}-api
  namespace: {{ .Release.Namespace }}
  labels:
    {{- include "switchpost.labels" . | nindent 4 }}
    app.kubernetes.io/component: {{ $fullname }}-api
spec:
  minAvailable: {{ .Values.pdb.api.minAvailable }}
  selector:
    matchLabels:
      app.kubernetes.io/component: {{ $fullname }}-api
{{- end }}
```

**Step 4:** Write `pdb-runner.yaml` — same pattern with `runner.*` and `pdb.runner.*`.

**Step 5:** Write tests: HPA rendered only when both enabled + autoscaling.enabled, correct target ref, correct min/max/CPU. PDB rendered only when both enabled, correct minAvailable, correct selector.

**Step 6: Run tests and commit**

```bash
helm unittest charts/switchpost/ -f 'tests/hpa_test.yaml' -f 'tests/pdb_test.yaml'
git add charts/switchpost/templates/hpa-*.yaml charts/switchpost/templates/pdb-*.yaml charts/switchpost/tests/hpa_test.yaml charts/switchpost/tests/pdb_test.yaml
git commit -m "feat(switchpost): add native HPA and PDB templates and tests"
```

---

## Task 9: switchpost chart — NetworkPolicy template + test

**Files:**
- Create: `charts/switchpost/templates/networkpolicy.yaml`
- Create: `charts/switchpost/tests/networkpolicy_test.yaml`

**Step 1: Write `charts/switchpost/templates/networkpolicy.yaml`**

This file contains all 11 NetworkPolicy resources, each guarded by `{{- if .Values.networkPolicy.enabled }}`. Some also check additional conditions (dashboard.enabled, telemetry.tracingEnabled).

The policies are (all in one file, separated by `---`):
1. `deny-all` — default deny for `app.kubernetes.io/part-of: switchpost` pods
2. `allow-egress-dns` — UDP+TCP 53 for all switchpost pods
3. `allow-ingress-api` — TCP 8080+9090 to api component pods
4. `allow-ingress-runner` — TCP 9090 to runner component pods
5. `allow-ingress-scheduler` — TCP 9090 to scheduler component pods
6. `allow-ingress-dashboard` — TCP 3000 to dashboard pods (also needs `dashboard.enabled`)
7. `allow-egress-dashboard-api` — dashboard pods to api pods on TCP 8080 (also needs `dashboard.enabled`)
8. `allow-egress-postgres` — TCP 5432 for all switchpost pods
9. `allow-egress-redis` — TCP 6379 for all switchpost pods
10. `allow-egress-https` — TCP 443 for all switchpost pods
11. `allow-egress-otlp` — TCP 4317+4318 for switchpost pods (also needs `telemetry.tracingEnabled`)

Each policy follows this pattern:
```yaml
{{- if .Values.networkPolicy.enabled }}
{{- $fullname := include "switchpost.fullname" . -}}
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: {{ $fullname }}-<policy-name>
  namespace: {{ .Release.Namespace }}
  labels:
    {{- include "switchpost.labels" . | nindent 4 }}
spec:
  podSelector:
    matchLabels:
      <selector>
  policyTypes:
    - <Ingress|Egress|both>
  <ingress/egress rules>
{{- end }}
```

Policies 6, 7 use: `{{- if and .Values.networkPolicy.enabled .Values.dashboard.enabled }}`
Policy 11 uses: `{{- if and .Values.networkPolicy.enabled .Values.telemetry.tracingEnabled }}`

**Step 2: Write tests**

Test: 0 documents when `networkPolicy.enabled: false` (default). When enabled: correct count (11 with dashboard+tracing enabled), correct names, correct selectors, correct ports. Test compound conditions (dashboard disabled reduces count, tracing disabled reduces count).

**Step 3: Run tests and commit**

```bash
helm unittest charts/switchpost/ -f 'tests/networkpolicy_test.yaml'
git add charts/switchpost/templates/networkpolicy.yaml charts/switchpost/tests/networkpolicy_test.yaml
git commit -m "feat(switchpost): add native NetworkPolicy template and tests"
```

---

## Task 10: switchpost chart — ServiceMonitor + Migration Job templates + tests

**Files:**
- Create: `charts/switchpost/templates/servicemonitor.yaml`
- Create: `charts/switchpost/templates/job-migrate.yaml`
- Create: `charts/switchpost/tests/servicemonitor_test.yaml`
- Create: `charts/switchpost/tests/job-migrate_test.yaml`

**Step 1: Write `charts/switchpost/templates/servicemonitor.yaml`**

Contains 3 ServiceMonitors (api, runner, scheduler), each guarded by `metrics.serviceMonitor.enabled` AND the component's `enabled` flag.

```yaml
{{/*
Copyright 2026 SwitchPost Authors
SPDX-License-Identifier: Apache-2.0
*/}}
{{- if .Values.metrics.serviceMonitor.enabled }}
{{- $fullname := include "switchpost.fullname" . -}}
{{- if .Values.api.enabled }}
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: {{ $fullname }}-api
  namespace: {{ .Release.Namespace }}
  labels:
    {{- include "switchpost.labels" . | nindent 4 }}
    app.kubernetes.io/component: {{ $fullname }}-api
    {{- with .Values.metrics.serviceMonitor.labels }}
    {{- toYaml . | nindent 4 }}
    {{- end }}
spec:
  selector:
    matchLabels:
      app.kubernetes.io/component: {{ $fullname }}-api
  endpoints:
    - port: metrics
      interval: {{ .Values.metrics.serviceMonitor.interval }}
      scrapeTimeout: {{ .Values.metrics.serviceMonitor.scrapeTimeout }}
{{- end }}
---
{{- if .Values.runner.enabled }}
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: {{ $fullname }}-runner
  namespace: {{ .Release.Namespace }}
  labels:
    {{- include "switchpost.labels" . | nindent 4 }}
    app.kubernetes.io/component: {{ $fullname }}-runner
    {{- with .Values.metrics.serviceMonitor.labels }}
    {{- toYaml . | nindent 4 }}
    {{- end }}
spec:
  selector:
    matchLabels:
      app.kubernetes.io/component: {{ $fullname }}-runner
  endpoints:
    - port: metrics
      interval: {{ .Values.metrics.serviceMonitor.interval }}
      scrapeTimeout: {{ .Values.metrics.serviceMonitor.scrapeTimeout }}
{{- end }}
---
{{- if .Values.scheduler.enabled }}
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: {{ $fullname }}-scheduler
  namespace: {{ .Release.Namespace }}
  labels:
    {{- include "switchpost.labels" . | nindent 4 }}
    app.kubernetes.io/component: {{ $fullname }}-scheduler
    {{- with .Values.metrics.serviceMonitor.labels }}
    {{- toYaml . | nindent 4 }}
    {{- end }}
spec:
  selector:
    matchLabels:
      app.kubernetes.io/component: {{ $fullname }}-scheduler
  endpoints:
    - port: metrics
      interval: {{ .Values.metrics.serviceMonitor.interval }}
      scrapeTimeout: {{ .Values.metrics.serviceMonitor.scrapeTimeout }}
{{- end }}
{{- end }}
```

**Step 2: Write `charts/switchpost/templates/job-migrate.yaml`**

```yaml
{{/*
Copyright 2026 SwitchPost Authors
SPDX-License-Identifier: Apache-2.0
*/}}
{{- if .Values.migration.enabled }}
{{- $fullname := include "switchpost.fullname" . -}}
apiVersion: batch/v1
kind: Job
metadata:
  name: {{ $fullname }}-migrate
  namespace: {{ .Release.Namespace }}
  labels:
    {{- include "switchpost.labels" . | nindent 4 }}
  annotations:
    "helm.sh/hook": pre-install,pre-upgrade
    "helm.sh/hook-weight": "-5"
    "helm.sh/hook-delete-policy": before-hook-creation
spec:
  backoffLimit: {{ .Values.migration.backoffLimit }}
  activeDeadlineSeconds: {{ .Values.migration.activeDeadlineSeconds }}
  template:
    metadata:
      labels:
        {{- include "switchpost.labels" . | nindent 8 }}
    spec:
      restartPolicy: OnFailure
      serviceAccountName: {{ include "switchpost.serviceAccountName" . }}
      {{- with .Values.imagePullSecrets }}
      imagePullSecrets:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      securityContext:
        {{- toYaml .Values.podSecurityContext | nindent 8 }}
      volumes:
        - name: tmp
          emptyDir: {}
      containers:
        - name: migrate
          image: {{ include "switchpost.image" . }}
          imagePullPolicy: {{ .Values.image.pullPolicy }}
          args:
            - migrate
            - --direction=up
          envFrom:
            - configMapRef:
                name: {{ $fullname }}-config
            {{- range .Values.extraEnvFrom }}
            - {{- toYaml . | nindent 14 }}
            {{- end }}
          resources:
            {{- toYaml .Values.migration.resources | nindent 12 }}
          securityContext:
            {{- toYaml .Values.containerSecurityContext | nindent 12 }}
          volumeMounts:
            - name: tmp
              mountPath: /tmp
{{- end }}
```

**Step 3: Write tests for both**

ServiceMonitor tests: 0 documents by default (disabled), 3 when enabled with all components, correct selectors/endpoints/interval. Job tests: rendered by default, correct hook annotations, correct args, correct backoffLimit/activeDeadlineSeconds, 0 documents when `migration.enabled: false`.

**Step 4: Run tests and commit**

```bash
helm unittest charts/switchpost/ -f 'tests/servicemonitor_test.yaml' -f 'tests/job-migrate_test.yaml'
git add charts/switchpost/templates/servicemonitor.yaml charts/switchpost/templates/job-migrate.yaml charts/switchpost/tests/servicemonitor_test.yaml charts/switchpost/tests/job-migrate_test.yaml
git commit -m "feat(switchpost): add native ServiceMonitor and migration Job templates and tests"
```

---

## Task 11: switchpost chart — Full verification

**Step 1: Run all tests**

```bash
helm unittest charts/switchpost/
```

Expected: All tests pass.

**Step 2: Run helm lint**

```bash
helm lint charts/switchpost/
```

Expected: No errors.

**Step 3: Render templates visually**

```bash
helm template switchpost charts/switchpost/ --set networkPolicy.enabled=true --set metrics.serviceMonitor.enabled=true --set dashboard.enabled=true --set api.ingress.enabled=true --set api.ingress.host=api.example.com
```

Visually inspect output to confirm all resources render correctly.

**Step 4: Commit any fixes**

```bash
git add -A charts/switchpost/
git commit -m "fix(switchpost): address any issues found during full verification"
```

(Skip if no fixes needed.)

---

## Task 12: switchpost-operator chart — Remove Hull, write `_helpers.tpl`, update `values.yaml`

**Files:**
- Delete: `charts/switchpost-operator/Chart.lock`
- Delete: `charts/switchpost-operator/charts/` (entire directory)
- Delete: `charts/switchpost-operator/templates/hull.yaml`
- Modify: `charts/switchpost-operator/Chart.yaml`
- Modify: `charts/switchpost-operator/templates/_helpers.tpl`
- Modify: `charts/switchpost-operator/values.yaml`

**Step 1: Remove Hull artifacts**

Delete `Chart.lock`, `charts/` directory, and `templates/hull.yaml` from the operator chart.

**Step 2: Edit `Chart.yaml` — remove Hull dependency**

Remove the `dependencies:` section.

**Step 3: Write `charts/switchpost-operator/templates/_helpers.tpl`**

Same pattern as switchpost chart but with `switchpost-operator` prefix:

```
{{/*
Copyright 2026 SwitchPost Authors
SPDX-License-Identifier: Apache-2.0
*/}}

{{- define "switchpost-operator.fullname" -}}
{{- .Values.fullnameOverride | default .Release.Name }}
{{- end }}

{{- define "switchpost-operator.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "switchpost-operator.labels" -}}
helm.sh/chart: {{ include "switchpost-operator.chart" . }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: switchpost-operator
{{- end }}

{{- define "switchpost-operator.selectorLabels" -}}
app.kubernetes.io/name: {{ include "switchpost-operator.fullname" . }}
{{- end }}

{{- define "switchpost-operator.serviceAccountName" -}}
{{- if .Values.serviceAccount.name -}}
{{- .Values.serviceAccount.name }}
{{- else if .Values.serviceAccount.create -}}
{{- include "switchpost-operator.fullname" . }}
{{- else -}}
default
{{- end }}
{{- end }}

{{- define "switchpost-operator.image" -}}
{{- printf "%s:%s" .Values.image.repository (.Values.image.tag | default .Chart.AppVersion) }}
{{- end }}
```

**Step 4: Update `values.yaml`**

Remove the entire `hull:` section (lines 132-399). Keep everything above it unchanged.

**Step 5: Run helm lint and commit**

```bash
helm lint charts/switchpost-operator/
git add -A charts/switchpost-operator/
git commit -m "refactor(operator): remove Hull dependency and prepare for native templates"
```

---

## Task 13: switchpost-operator chart — RBAC templates + tests

**Files:**
- Create: `charts/switchpost-operator/templates/serviceaccount.yaml`
- Create: `charts/switchpost-operator/templates/clusterrole.yaml`
- Create: `charts/switchpost-operator/templates/clusterrolebinding.yaml`
- Create: `charts/switchpost-operator/tests/serviceaccount_test.yaml`
- Create: `charts/switchpost-operator/tests/clusterrole_test.yaml`

**Step 1: Write `serviceaccount.yaml`**

Simple ServiceAccount, guarded by `serviceAccount.create`, using `switchpost-operator.serviceAccountName` helper.

**Step 2: Write `clusterrole.yaml`**

Contains the full ClusterRole `manager` with all RBAC rules from the Hull values.yaml. The rules are verbatim from the current `hull.objects.clusterrole.manager.rules` (lines 164-226 of the operator values.yaml). Guard: `serviceAccount.create`.

**Step 3: Write `clusterrolebinding.yaml`**

Binds the SA to the ClusterRole. References `{{ .Release.Namespace }}` for the subject namespace. Guard: `serviceAccount.create`.

**Step 4: Write tests**

Test SA creation/disable, correct ClusterRole rules count and key permissions, ClusterRoleBinding references correct role and SA.

**Step 5: Run tests and commit**

```bash
helm unittest charts/switchpost-operator/ -f 'tests/serviceaccount_test.yaml' -f 'tests/clusterrole_test.yaml'
git add charts/switchpost-operator/templates/serviceaccount.yaml charts/switchpost-operator/templates/clusterrole.yaml charts/switchpost-operator/templates/clusterrolebinding.yaml charts/switchpost-operator/tests/
git commit -m "feat(operator): add native RBAC templates and tests"
```

---

## Task 14: switchpost-operator chart — Refactor deployment + service templates + tests

**Files:**
- Modify: `charts/switchpost-operator/templates/deployment.yaml` (update to use helpers)
- Create: `charts/switchpost-operator/templates/service-webhook.yaml`
- Create: `charts/switchpost-operator/templates/service-metrics.yaml`
- Create: `charts/switchpost-operator/tests/deployment_test.yaml`
- Create: `charts/switchpost-operator/tests/service_test.yaml`

**Step 1: Update existing `deployment.yaml`**

The file already exists as a native template. Update it to use `switchpost-operator.labels`, `switchpost-operator.selectorLabels`, `switchpost-operator.serviceAccountName`, and `switchpost-operator.image` helpers instead of inline expressions.

**Step 2: Write `service-webhook.yaml`**

```yaml
{{- if .Values.webhook.enabled }}
{{- $fullname := include "switchpost-operator.fullname" . -}}
apiVersion: v1
kind: Service
metadata:
  name: {{ $fullname }}-webhook
  namespace: {{ .Release.Namespace }}
  labels:
    {{- include "switchpost-operator.labels" . | nindent 4 }}
spec:
  type: ClusterIP
  selector:
    {{- include "switchpost-operator.selectorLabels" . | nindent 4 }}
  ports:
    - name: https
      port: 443
      targetPort: {{ .Values.webhook.port }}
      protocol: TCP
{{- end }}
```

**Step 3: Write `service-metrics.yaml`**

Always rendered. Port from `trimPrefix ":" .Values.metricsBindAddress | int`.

**Step 4: Write tests**

Deployment: renders with defaults, correct command flags, correct ports, webhook volume mount when enabled, no webhook volume when disabled, correct probes, correct image.

Services: webhook service only when `webhook.enabled`, metrics service always rendered, correct ports.

**Step 5: Run tests and commit**

```bash
helm unittest charts/switchpost-operator/ -f 'tests/deployment_test.yaml' -f 'tests/service_test.yaml'
git add charts/switchpost-operator/templates/deployment.yaml charts/switchpost-operator/templates/service-*.yaml charts/switchpost-operator/tests/deployment_test.yaml charts/switchpost-operator/tests/service_test.yaml
git commit -m "feat(operator): refactor deployment to use helpers, add service templates and tests"
```

---

## Task 15: switchpost-operator chart — Cert-manager + Webhook + NetworkPolicy + ServiceMonitor + tests

**Files:**
- Modify: `charts/switchpost-operator/templates/cert-manager.yaml` (update labels to use helpers)
- Modify: `charts/switchpost-operator/templates/validatingwebhookconfiguration.yaml` (update labels)
- Create: `charts/switchpost-operator/templates/networkpolicy.yaml`
- Create: `charts/switchpost-operator/templates/servicemonitor.yaml`
- Create: `charts/switchpost-operator/tests/cert-manager_test.yaml`
- Create: `charts/switchpost-operator/tests/webhook_test.yaml`
- Create: `charts/switchpost-operator/tests/networkpolicy_test.yaml`
- Create: `charts/switchpost-operator/tests/servicemonitor_test.yaml`

**Step 1: Update cert-manager.yaml and validatingwebhookconfiguration.yaml**

Update existing native templates to use `switchpost-operator.labels` helper instead of inline label blocks. Functional behavior stays identical.

**Step 2: Write `networkpolicy.yaml`**

Contains 6 policies:
1. `deny-all` — default deny for operator pods
2. `allow-egress-dns` — UDP+TCP 53
3. `allow-egress-apiserver` — TCP 443+6443
4. `allow-ingress-webhook` — TCP `webhook.port` (needs `webhook.enabled`)
5. `allow-ingress-metrics` — TCP `metricsBindAddress` port
6. `allow-egress-https` — TCP 443+8080

All guarded by `networkPolicy.enabled`. Policy 4 also needs `webhook.enabled`.

**Step 3: Write `servicemonitor.yaml`**

Single ServiceMonitor guarded by `metrics.serviceMonitor.enabled`.

**Step 4: Write tests for all four**

cert-manager: self-signed issuer when no issuerRef, certificate with correct DNS SANs, not rendered when webhook/certManager disabled.
webhook: 3 webhooks, correct paths, correct annotations for cert-manager CA injection.
networkpolicy: 0 documents when disabled, correct count when enabled, compound conditions.
servicemonitor: not rendered by default, correct selector and endpoints when enabled.

**Step 5: Run tests and commit**

```bash
helm unittest charts/switchpost-operator/
git add -A charts/switchpost-operator/
git commit -m "feat(operator): add native NetworkPolicy, ServiceMonitor templates, update cert-manager/webhook labels, add tests"
```

---

## Task 16: switchpost-operator chart — Full verification

**Step 1: Run all tests**

```bash
helm unittest charts/switchpost-operator/
```

**Step 2: Run helm lint**

```bash
helm lint charts/switchpost-operator/
```

**Step 3: Render templates**

```bash
helm template switchpost-operator charts/switchpost-operator/ --set networkPolicy.enabled=true --set metrics.serviceMonitor.enabled=true
```

Visually inspect output.

**Step 4: Commit any fixes**

---

## Task 17: CI update + final verification

**Files:**
- Modify: `.github/workflows/ci.yml`

**Step 1: Update CI workflow**

Add helm-unittest to CI and add operator chart to lint:

```yaml
name: CI

on:
  push:
    branches: [main]
  pull_request:
    branches: [main]

permissions:
  contents: read

jobs:
  helm-lint:
    name: Helm Lint
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Set up Helm
        uses: azure/setup-helm@v4

      - name: Lint switchpost chart
        run: helm lint charts/switchpost/

      - name: Lint switchpost-operator chart
        run: helm lint charts/switchpost-operator/

  helm-test:
    name: Helm Unit Tests
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Set up Helm
        uses: azure/setup-helm@v4

      - name: Install helm-unittest plugin
        run: helm plugin install https://github.com/helm-unittest/helm-unittest

      - name: Test switchpost chart
        run: helm unittest charts/switchpost/

      - name: Test switchpost-operator chart
        run: helm unittest charts/switchpost-operator/
```

**Step 2: Run full verification locally**

```bash
helm lint charts/switchpost/ && helm lint charts/switchpost-operator/
helm unittest charts/switchpost/ && helm unittest charts/switchpost-operator/
```

**Step 3: Commit**

```bash
git add .github/workflows/ci.yml
git commit -m "ci: add helm-unittest and operator chart to CI pipeline"
```
