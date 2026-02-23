# Contributing to SwitchPost Helm Charts

Thank you for your interest in contributing. This document covers the process for submitting changes
to the SwitchPost Helm charts.

## Getting Started

1. Fork and clone the repository.
2. Install prerequisites: Helm 3.12+ and a Kubernetes cluster (kind, minikube, or a remote cluster).
3. Download chart dependencies:

   ```bash
   make dep-update
   ```

4. Verify the chart lints cleanly:

   ```bash
   make lint
   ```

## Branch Naming

Use the following prefixes for branch names:

- `feat/` -- new features or chart resources
- `fix/` -- bug fixes
- `chore/` -- maintenance, dependency updates, CI changes
- `docs/` -- documentation-only changes

## Commit Messages

This repository follows [Conventional Commits](https://www.conventionalcommits.org/). Commit
messages are validated by a pre-commit hook.

```
feat: add PodMonitor for runner metrics
fix: correct network policy port for scheduler
chore: bump HULL dependency to 1.36.0
docs: update README with new adapter options
```

## Code Style

- YAML files use 2-space indentation.
- All Kubernetes objects are defined in `values.yaml` using HULL conventions -- do not add raw
  templates to the `templates/` directory.
- Use `staticName: true` and `metadataNameOverride` for predictable resource names.
- Keep values well-commented with inline documentation.

## Testing

Before submitting a pull request, verify your changes with:

```bash
# Lint
make lint

# Render templates and inspect output
make template

# (Optional) Install against a test cluster
helm install test charts/switchpost/ --namespace test --dry-run --debug
```

If you have access to a real cluster, test the full install/upgrade cycle.

## Pull Request Process

1. Create a branch from `main` with the appropriate prefix.
2. Make your changes and commit with conventional commit messages.
3. Run `make lint` and `make template` to verify correctness.
4. Push your branch and open a pull request against `main`.
5. Fill out the PR template describing your changes.
6. A maintainer will review and merge your PR.

## License

By contributing, you agree that your contributions will be licensed under the Apache License 2.0.
