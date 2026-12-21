local routing = import 'gateway-routing.libsonnet';
local k = import 'k.libsonnet';
local helm = import 'k3s-helm.libsonnet';
local weebcluster = import 'weebcluster.libsonnet';

local envName = 'gitea';
local namespace = 'gitea';
local appConfig = {
  appName: 'gitea',
  subdomain: 'kise',
  primaryDomains: [weebcluster.domain],
};
local hostname = appConfig.subdomain + '.' + weebcluster.domain;

local scheme = if weebcluster.defaultAppConfig.tlsEnabled then 'https' else 'http';
local values = std.parseYaml(importstr 'values.yaml') + {
  gitea+: {
    config+: {
      server+: {
        DOMAIN: hostname,
        ROOT_URL: '%s://%s' % [scheme, hostname],
      },
    },
  },
};

// The pinned chart owns the backend Service.
local httpService = {
  metadata: { name: 'gitea-http' },
  spec: { ports: [{ name: 'http', port: 3000 }] },
};

local giteaEnv = {
  local chartConfig = {
    chartId: 'gitea',
    targetNamespace: namespace,
    values: values,
  },

  namespace: k.core.v1.namespace.new(namespace),

  helmChart: helm.newHelmChart(chartConfig),

  routes: weebcluster.newGatewayRoutes(httpService, appConfig),
  sshRoutes: routing.tcpRoutes(weebcluster.gateway, 'gitea-ssh', 22, { name: 'gitea-ssh', port: 22 }),
};

weebcluster.newTankaEnv(envName, namespace, giteaEnv)
