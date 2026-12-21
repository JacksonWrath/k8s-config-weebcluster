local k = import 'k.libsonnet';
local weebcluster = import 'weebcluster.libsonnet';
local eg = (import 'envoy-gateway.libsonnet').gateway.v1alpha1;
local helm = import 'k3s-helm.libsonnet';
local prometheusLib = import 'prometheus/main.libsonnet';

// Aliases
local role = k.rbac.v1.role;
local roleBinding = k.rbac.v1.roleBinding;
local policyRule = k.rbac.v1.policyRule;
local subject = k.rbac.v1.subject;
local serviceAccount = k.core.v1.serviceAccount;

local envName = 'rook-ceph';
local namespace = 'rook-ceph';

local appConfig = weebcluster.defaultAppConfig + {
  cephImage: 'quay.io/ceph/ceph:v19.2.3',
};

local dashboardRoutingConfig = {
  appName: 'dashboard',
  subdomain: 'ceph',
};

local rgwRoutingConfig = {
  appName: 'rgw',
  subdomain: 'mako',
};

// Rook owns these Services. Include only the fields needed for route construction.
local dashboardService = {
  metadata: { name: 'rook-ceph-mgr-dashboard' },
  spec: { ports: [{ name: 'http-dashboard', port: 7000 }] },
};
local rgwService = {
  metadata: { name: 'rook-ceph-rgw-objectify-me-daddy' },
  spec: { ports: [{ name: 'http', port: 80 }] },
};

local rookCephEnv = {
  local chartConfig = {
    chartId: 'rook-ceph',
    targetNamespace: namespace,
  },

  namespace: k.core.v1.namespace.new(namespace),

  rookOperatorHelmChart: helm.newHelmChart(chartConfig),

  cephCluster: std.parseYaml(importstr 'manifests/cephcluster.yaml') +
    {
      spec+: {
        cephVersion: {
          image: appConfig.cephImage,
        },
      },
    },

  dashboardRoutes: weebcluster.newGatewayRoutes(dashboardService, dashboardRoutingConfig, servicePortName='http-dashboard'),
  rgwRoutes: weebcluster.newGatewayRoutes(rgwService, rgwRoutingConfig),

  // S3 signatures cover the object URI. Preserve escaped and repeated slashes here.
  [if appConfig.tlsEnabled then 'rgwClientTrafficPolicy']:
    eg.clientTrafficPolicy.new('rgw-path') +
    eg.clientTrafficPolicy.spec.withTargetRefs([
      { group: 'gateway.networking.k8s.io', kind: 'ListenerSet', name: rgwRoutingConfig.appName },
    ]) +
    eg.clientTrafficPolicy.spec.path.withDisableMergeSlashes(true) +
    eg.clientTrafficPolicy.spec.path.withEscapedSlashesAction('KeepUnchanged') +
    eg.clientTrafficPolicy.spec.clientIPDetection.withDirectSourceIP({}),

  monitoring: {
    rbac: {
      // Allow creation of monitoring resources
      rookCephMonitor: {
        role: role.new('rook-ceph-monitor') +
          role.withRules([
            policyRule.withApiGroups('monitoring.coreos.com') +
            policyRule.withResources('servicemonitors') +
            policyRule.withVerbs(['get', 'list', 'watch', 'create', 'update', 'delete']),
          ]),
        roleBinding: roleBinding.new('rook-ceph-monitor') +
          roleBinding.bindRole(self.role) +
          roleBinding.withSubjects(
            subject.withKind('ServiceAccount') +
            subject.withName('rook-ceph-system') +
            subject.withNamespace(namespace)
          ),
      },
      // Allow management of monitoring resources in the mgr
      rookCephMonitorMgr: {
        role: role.new('rook-ceph-monitor-mgr') +
          role.withRules([
            policyRule.withApiGroups('monitoring.coreos.com') +
            policyRule.withResources('servicemonitors') +
            policyRule.withVerbs(['get', 'list', 'create', 'update']),
          ]),
        roleBinding: roleBinding.new('rook-ceph-monitor-mgr') +
          roleBinding.bindRole(self.role) +
          roleBinding.withSubjects(
            subject.withKind('ServiceAccount') +
            subject.withName('rook-ceph-mgr') +
            subject.withNamespace(namespace)
          )
      },
    },
    serviceMonitors: {
      // ServiceMonitors for Prometheus.
      local serviceMonitor = prometheusLib.monitoring.v1.serviceMonitor,
      mgrServiceMonitor: serviceMonitor.new('ceph-mgr-servicemonitor')
        + serviceMonitor.spec.selector.withMatchLabels({app: 'rook-ceph-mgr', rook_cluster: 'rook-ceph'})
        + serviceMonitor.spec.withEndpoints(
            serviceMonitor.spec.endpoints.withPort('http-metrics')
              + serviceMonitor.spec.endpoints.withHonorLabels(true),
          ),
      exporterServiceMonitor: serviceMonitor.new('ceph-exporter-servicemonitor')
        + serviceMonitor.spec.selector.withMatchLabels({app: 'rook-ceph-exporter', rook_cluster: 'rook-ceph'})
        + serviceMonitor.spec.withEndpoints(serviceMonitor.spec.endpoints.withPort('ceph-exporter-http-metrics')),
    },
  },
};

weebcluster.newTankaEnv(envName, namespace, rookCephEnv)