# SwitchPost Helm Charts

Helm charts for deploying [SwitchPost](https://github.com/switchpost/switchpost) to Kubernetes.

## Charts

| Chart                                                    | Description                                               |
|----------------------------------------------------------|-----------------------------------------------------------|
| [switchpost](charts/switchpost/)                         | SwitchPost task scheduling platform                       |
| [switchpost-dashboard](charts/switchpost-dashboard/)     | SwitchPost web dashboard                                  |
| [switchpost-operator](charts/switchpost-operator/)       | Kubernetes operator for declarative SwitchPost management |

## Prerequisites

- Kubernetes 1.26+
- Helm 3.12+
- [cert-manager](https://cert-manager.io/) (required for switchpost-operator webhook TLS)

## Quick Start — SwitchPost Platform

```bash
# Create a namespace
kubectl create namespace switchpost

# Create secrets (at minimum, the Postgres DSN)
kubectl create secret generic switchpost-postgres \
  --namespace switchpost \
  --from-literal=SWITCHPOST_POSTGRES__DSN='postgres://user:pass@host:5432/switchpost'

# Install the chart
helm install switchpost charts/switchpost/ \
  --namespace switchpost \
  --set extraEnvFrom[0].secretRef.name=switchpost-postgres
```

## Quick Start — SwitchPost Operator

```bash
# Create a namespace
kubectl create namespace switchpost-operator-system

# Install the operator (includes CRDs)
helm install switchpost-operator charts/switchpost-operator/ \
  --namespace switchpost-operator-system
```

Then create SwitchPost resources declaratively:

```yaml
apiVersion: switchpost.io/v1alpha1
kind: Connection
metadata:
  name: default
spec:
  baseURL: https://switchpost.example.com
  adminKeySecretRef:
    name: switchpost-admin-key
    key: api-key
```

## Architecture — SwitchPost Platform

A single chart deploys the full SwitchPost platform:

| Component     | Description                              | Default  |
|---------------|------------------------------------------|----------|
| **API**       | HTTP API server                          | Enabled  |
| **Runner**    | Task execution workers                   | Enabled  |
| **Scheduler** | Cron trigger evaluator (single replica)  | Enabled  |
| **Migration** | Schema migration job (Helm hook)         | Enabled  |

All backend components share a single container image (`switchpost/switchpost`) and are differentiated
by the `--service` flag. The web dashboard is deployed separately via the `switchpost-dashboard` chart.

## Architecture — SwitchPost Operator

The operator manages SwitchPost resources via Custom Resource Definitions:

| CRD                | Description                                    |
|--------------------|------------------------------------------------|
| **Instance**       | Deploy a full SwitchPost server                |
| **Connection**     | Connect to an existing SwitchPost server       |
| **Tenant**         | Manage tenants                                 |
| **Task**           | Define tasks with retry policies               |
| **Trigger**        | Attach triggers (cron, HTTP, event, queue)     |
| **Principal**      | Manage API keys and user identities            |
| **PolicyBinding**  | Assign RBAC roles to principals                |

## Configuration

See each chart's `values.yaml` for the full list of configuration options.

## Development

```bash
# Lint all charts
make lint

# Run unit tests
make test

# Render templates locally
make template
```

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) for guidelines on submitting changes.

## License

Apache 2.0 -- see [LICENSE](LICENSE) for details.
