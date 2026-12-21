# Project guidance

## Structure and shared configuration

- This repository defines the Weebcluster Kubernetes configuration using Tanka
  and Jsonnet. Application environments live in `tanka/environments/`; shared
  libraries and cluster defaults live in `tanka/lib/`.
- Keep application-specific resources and supporting files with their environment.
  Reuse shared helpers for common behavior rather than duplicating manifests.
- Use `weebcluster.libsonnet` for the selected cluster and `k.libsonnet` for
  Kubernetes API constructors. Keep cluster-specific settings in
  `weebcluster-actual.libsonnet` or `miniweeb.libsonnet`, and shared behavior in
  `cluster-base.libsonnet` or `utils.libsonnet`.
- Maintain image references in `tanka/lib/images.libsonnet` and chart versions
  and sources in `tanka/lib/charts.libsonnet`.
- Manage Jsonnet dependencies through `tanka/jsonnetfile.json` and its lock file.
  Run `jb install` from `tanka/` when dependencies need installing; keep the lock
  file consistent with intentional dependency changes. Do not edit `tanka/vendor/`
  or neighboring dependency repositories as part of an unrelated change.
- Keep cluster bootstrap and operational documentation in `cluster-configuration/`
  and host setup documentation in `host-configuration/`.
- Read [Application routing](cluster-configuration/application-routing.md) when
  exposing a service, changing access or TLS, or upgrading Gateway dependencies.

## Jsonnet style

- Follow nearby code: two-space indentation, single-quoted strings, trailing
  commas in multiline objects and arrays, and descriptive camelCase local names.
- Define imports and Kubernetes API aliases near the top. Use local `envName`
  and `namespace` values, then return `weebcluster.newTankaEnv(...)`; environments
  use inline Tanka specifications rather than separate `spec.json` files.
- Prefer existing constructors and mixins, including `newStandardApp` and the
  storage helpers, where they fit. Inspect the installed library API before
  introducing a new mixin call.
- Preserve Jsonnet inheritance and hidden-field behavior (`+:`, `::`, `+::`)
  when extending existing objects. Avoid replacing nested configuration when
  the intent is to add to it.
- Format touched Jsonnet files with `tk fmt <files>` and keep unrelated formatting
  changes out of the diff.

## k3s Helm charts

- **Every `HelmChart` managed by the k3s helm-controller must have
  `metadata.namespace: helmcharts`, never the application's namespace.**
  Set `spec.targetNamespace` to the namespace where the application's workloads
  belong. These are separate namespace settings.
- Use `tanka/lib/k3s-helm.libsonnet`'s `newHelmChart` helper, which defaults the
  resource namespace to `helmcharts`. Do not override `resourceNamespace` or use
  `withNamespace` to move a chart into the application's namespace;
  `targetNamespace` / `withTargetNamespace` controls the workload destination.
- The `tanka/environments/helmcharts` environment owns the shared `helmcharts`
  namespace. Keep chart names, repositories or OCI references, and version pins
  in `charts.libsonnet`, with application-specific values in the environment.

## Validation and cluster changes

- Read [Operational guidance](cluster-configuration/operational-guidance.md)
  when planning a deployment, migration, rollback, or resource retirement.
- Render affected environments with `tk show tanka/environments/<environment>`;
  use `--target='<kind>/<name>'` to focus review when appropriate. Check resource
  namespaces, names, selectors, and the effect of shared-library changes on
  their consumers. Run `git diff --check` before finishing.
- Rendered environments can contain Secrets. Keep full output out of chat and
  committed files. When capturing `tk show` output, use
  `--dangerous-allow-redirect` and a private temporary location.
- Treat repository edits and live operations as separate scopes. Apply, prune,
  alter DNS or router state, or delete persistent data only when the user's
  request authorizes those actions. Confirm the intended cluster; use an explicit
  context for `kubectl` and check the selected Tanka environment's API server.
- Keep deployments narrowly targeted and follow the relevant runbook. `tk apply`
  does not remove resources deleted from Jsonnet; review a prune dry run before
  authorized cleanup and preserve retained PVCs unless removal was requested.
