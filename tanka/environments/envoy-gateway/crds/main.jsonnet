local cluster = import 'weebcluster.libsonnet';

// Upstream YAML files may contain either one object or multiple documents.
local resources(raw) =
  local parsed = std.parseYaml(raw);
  if std.isArray(parsed) then parsed else [parsed];

// Apply first and wait for CRDs to be Established before the controller.
// jsonnetfile.json pins both CRD sources. Installing them separately keeps
// the controller's Helm release Secret within its size limit.
// See https://github.com/helm/helm/pull/12277
cluster.newTankaEnv('envoy-gateway-crds', cluster.gateway.namespace, {
  crds: std.flattenArrays([
    // Standard Gateway API resources; no experimental APIs or fields.
    resources(importstr 'gateway-api-crds/gateway.networking.k8s.io_backendtlspolicies.yaml'),
    resources(importstr 'gateway-api-crds/gateway.networking.k8s.io_gatewayclasses.yaml'),
    resources(importstr 'gateway-api-crds/gateway.networking.k8s.io_gateways.yaml'),
    resources(importstr 'gateway-api-crds/gateway.networking.k8s.io_grpcroutes.yaml'),
    resources(importstr 'gateway-api-crds/gateway.networking.k8s.io_httproutes.yaml'),
    resources(importstr 'gateway-api-crds/gateway.networking.k8s.io_listenersets.yaml'),
    resources(importstr 'gateway-api-crds/gateway.networking.k8s.io_referencegrants.yaml'),
    resources(importstr 'gateway-api-crds/gateway.networking.k8s.io_tcproutes.yaml'),
    resources(importstr 'gateway-api-crds/gateway.networking.k8s.io_tlsroutes.yaml'),
    resources(importstr 'gateway-api-crds/gateway.networking.k8s.io_udproutes.yaml'),
    resources(importstr 'envoy-gateway-crds/gateway.envoyproxy.io_backends.yaml'),
    resources(importstr 'envoy-gateway-crds/gateway.envoyproxy.io_backendtrafficpolicies.yaml'),
    resources(importstr 'envoy-gateway-crds/gateway.envoyproxy.io_clienttrafficpolicies.yaml'),
    resources(importstr 'envoy-gateway-crds/gateway.envoyproxy.io_envoyextensionpolicies.yaml'),
    resources(importstr 'envoy-gateway-crds/gateway.envoyproxy.io_envoypatchpolicies.yaml'),
    resources(importstr 'envoy-gateway-crds/gateway.envoyproxy.io_envoyproxies.yaml'),
    resources(importstr 'envoy-gateway-crds/gateway.envoyproxy.io_httproutefilters.yaml'),
    resources(importstr 'envoy-gateway-crds/gateway.envoyproxy.io_securitypolicies.yaml'),
    // Keep Gateway API upgrade-safety resources alongside its CRDs.
    resources(importstr 'gateway-api-crds/gateway.networking.k8s.io_vap_safeupgrades.yaml'),
  ]),
})
