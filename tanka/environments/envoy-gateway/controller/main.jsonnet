local k = import 'k.libsonnet';
local helm = import 'k3s-helm.libsonnet';
local cluster = import 'weebcluster.libsonnet';

// Apply after envoy-gateway/crds. This environment owns the shared Namespace.
cluster.newTankaEnv('envoy-gateway-controller', cluster.gateway.namespace, {
  namespace: k.core.v1.namespace.new(cluster.gateway.namespace),
  helmChart: helm.newHelmChart({
    chartId: 'envoy-gateway',
    targetNamespace: cluster.gateway.namespace,
    values: {
      // Official Git CRDs are applied directly by envoy-gateway/crds.
      crds: { enabled: false },
      deployment: { replicas: 1 },
      config: { envoyGateway: {
        gateway: { controllerName: 'gateway.envoyproxy.io/gatewayclass-controller' },
        provider: { type: 'Kubernetes' },
      } },
    },
  }),
})
