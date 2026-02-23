# Hull-to-Native Helm Chart Conversion

## Context

Both SwitchPost Helm charts (`switchpost` and `switchpost-operator`) use Hull
(Helm Uniform Layer Library) v1.35.1 as a dependency. Hull lets you define all
Kubernetes objects declaratively in `values.yaml` instead of writing Go
templates. While this reduces boilerplate, it:

- Adds a ~1.35 MB library dependency to every chart
- Uses non-standard `_HT*`, `_HT!`, `_HT?` interpolation syntax that is
  unfamiliar to most Helm users
- Has known limitations (cannot template `command`/`args` fields, cannot
  template list fields in custom resources) that already forced 3 native
  templates in the operator chart
- Makes debugging harder because rendered output passes through Hull's
  abstraction layer
- Prevents use of standard Helm tooling for template inspection

## Decision

Convert both charts to standard native Helm templates. Remove the Hull
dependency entirely.

## Design

### Values Interface

The top-level `values.yaml` interface stays identical. All existing user-facing
keys (`image`, `api`, `runner`, `scheduler`, `dashboard`, `adapters`,
`telemetry`, `metrics`, `postgres`, `migration`, `serviceAccount`, etc.) keep
their names, types, and defaults.

Changes:
- Remove the entire `hull:` section from each chart's `values.yaml`
- Remove `envFrom` from values — the configmap ref is injected by templates;
  user secret refs move to a new `extraEnvFrom` list
- Remove `Chart.lock` and `charts/` directory (Hull tarballs)
- Remove Hull from `Chart.yaml` dependencies

### Named Templates (`_helpers.tpl`)

Each chart defines these shared templates:

| Template | Output |
|----------|--------|
| `switchpost.fullname` | `fullnameOverride \| default .Release.Name` |
| `switchpost.chart` | `<name>-<version>` for `helm.sh/chart` label |
| `switchpost.labels` | Standard labels: `helm.sh/chart`, `app.kubernetes.io/version`, `app.kubernetes.io/managed-by`, `app.kubernetes.io/part-of` |
| `switchpost.selectorLabels` | `app.kubernetes.io/name: <fullname>`, `app.kubernetes.io/component: <fullname>-<component>` |
| `switchpost.serviceAccountName` | Conditional on `serviceAccount.create` / `serviceAccount.name` |
| `switchpost.image` | `<repository>:<tag \| .Chart.AppVersion>` |

The operator chart uses the same pattern with `switchpost-operator` as the
`part-of` value.

### Template Files

**`switchpost` chart** (19 template files):

| File | Resource(s) | Condition |
|------|-------------|-----------|
| `configmap.yaml` | ConfigMap (Helm hook) | always |
| `serviceaccount.yaml` | SA + Role + RoleBinding | `serviceAccount.create` |
| `deployment-api.yaml` | Deployment | `api.enabled` |
| `deployment-runner.yaml` | Deployment | `runner.enabled` |
| `deployment-scheduler.yaml` | Deployment | `scheduler.enabled` |
| `deployment-dashboard.yaml` | Deployment | `dashboard.enabled` |
| `service-api.yaml` | Service | `api.enabled` |
| `service-runner.yaml` | Service | `runner.enabled` |
| `service-scheduler.yaml` | Service | `scheduler.enabled` |
| `service-dashboard.yaml` | Service | `dashboard.enabled` |
| `ingress-api.yaml` | Ingress | `api.enabled && api.ingress.enabled` |
| `ingress-dashboard.yaml` | Ingress | `dashboard.enabled && dashboard.ingress.enabled` |
| `hpa-api.yaml` | HPA | `api.enabled && api.autoscaling.enabled` |
| `hpa-runner.yaml` | HPA | `runner.enabled && runner.autoscaling.enabled` |
| `pdb-api.yaml` | PDB | `api.enabled && pdb.api.enabled` |
| `pdb-runner.yaml` | PDB | `runner.enabled && pdb.runner.enabled` |
| `networkpolicy.yaml` | 11 NetworkPolicies | `networkPolicy.enabled` |
| `servicemonitor.yaml` | 3 ServiceMonitors | `metrics.serviceMonitor.enabled` |
| `job-migrate.yaml` | Job (Helm hook) | `migration.enabled` |

**`switchpost-operator` chart** (10 template files):

| File | Resource(s) | Condition |
|------|-------------|-----------|
| `serviceaccount.yaml` | ServiceAccount | `serviceAccount.create` |
| `clusterrole.yaml` | ClusterRole | `serviceAccount.create` |
| `clusterrolebinding.yaml` | ClusterRoleBinding | `serviceAccount.create` |
| `deployment.yaml` | Deployment | always |
| `service-webhook.yaml` | Service | `webhook.enabled` |
| `service-metrics.yaml` | Service | always |
| `cert-manager.yaml` | Issuer + Certificate | `webhook.enabled && webhook.certManager.enabled` |
| `validatingwebhookconfiguration.yaml` | ValidatingWebhookConfig | `webhook.enabled` |
| `networkpolicy.yaml` | 6 NetworkPolicies | `networkPolicy.enabled` |
| `servicemonitor.yaml` | ServiceMonitor | `metrics.serviceMonitor.enabled` |

### Testing

Use the `helm-unittest` plugin. Each template file gets a corresponding test
file in `tests/`.

Test coverage per template:
1. Default rendering — renders with zero overrides
2. Enable/disable — toggling `enabled: false` produces 0 documents
3. Value propagation — resources, replicas, nodeSelector, tolerations, affinity
4. Conditional logic — autoscaling replicas vs static, compound conditions
5. Labels and naming — fullnameOverride, standard labels
6. Helm hooks — correct annotations on configmap and migration job

### Functional Parity

All current behavior is preserved:
- `app.kubernetes.io/part-of: switchpost` on all resources
- Static naming: `<fullname>-<component>` (no random suffixes)
- ConfigMap as Helm hook (pre-install, pre-upgrade, weight -10)
- Migration job as Helm hook (weight -5)
- All containers get envFrom with configmap + user secrets
- All containers mount emptyDir at /tmp (readOnlyRootFilesystem)
- Dashboard SWITCHPOST_API_URL defaults to http://<fullname>-api
- API/runner replicas respect autoscaling minReplicas when HPA enabled
- PDB selectors use app.kubernetes.io/component labels
- Operator CRDs in crds/ directory (unchanged)
- Operator webhook cert-manager integration (unchanged)
