local kube = import 'k.libsonnet';
local images = import 'images.libsonnet';
local utils = import 'utils.libsonnet';

// API object aliases
local volumeMount = kube.core.v1.volumeMount;
local container = kube.core.v1.container;
local containerPort = kube.core.v1.containerPort;
local pvc = kube.core.v1.persistentVolumeClaim;
local service = kube.core.v1.service;
local servicePort = kube.core.v1.servicePort;
local daemonSet = kube.apps.v1.daemonSet;
local podTemplateSpec = kube.apps.v1.deployment.spec.template.spec;

local appName = 'pihole';

local piholeAppConfig = {
  appName: appName,
  routeName: 'pihole-console',
  subdomain: 'saika',
  configVolSize: '10Gi',
  httpPortNumber: 80,
};

local prepullImage = images.images.pihole.prepullImage;
local piholeImage = images.images.pihole.image;
local dnsPortNumber = 53;

local labels = {
  app: appName,
};

{
  newPiholeEnvironment(namespace, cluster):: {
    local appConfig = cluster.defaultAppConfig + piholeAppConfig,
    namespace: kube.core.v1.namespace.new(namespace),

    configVolume: utils.newConfigVolume(appConfig.configVolSize, appConfig.configVolStorageClass, labels) {
      configPVC+: pvc.metadata.withLabelsMixin({
          'backup.restic.io/enabled': 'true',
        }),
      volumeMount+:: volumeMount.withMountPath('/etc/pihole'),
    },

    local dnsmasqVolName = 'dnsmasq-dot-d',
    dnsmasqVolume: {
      pvc: utils.newStandardPVC(dnsmasqVolName, '10Mi', appConfig.configVolStorageClass, labels)
        + pvc.metadata.withLabelsMixin({'backup.restic.io/enabled': 'true',}),
      volume:: utils.newVolumeFromPVC(dnsmasqVolName, self.pvc),
      volumeMount:: volumeMount.new(dnsmasqVolName, '/etc/dnsmasq.d'),
    },

    local piholeEnvMap = {
      TZ: 'US/Pacific',
    },
    local piholeContainer = utils.newHttpContainer(appName, piholeImage, appConfig.httpPortNumber) +
      container.withEnvMap(piholeEnvMap) + 
      container.withPortsMixin(utils.generateDnsContainerPorts()) +
      container.withVolumeMounts([self.configVolume.volumeMount, self.dnsmasqVolume.volumeMount]),

    piholeDeployment: utils.newSinglePodDeployment(appName, [piholeContainer], labels) +
      podTemplateSpec.withVolumes([self.configVolume.volume, self.dnsmasqVolume.volume]),

    local selectorLabels = self.piholeDeployment.spec.template.metadata.labels,
    piholeConsoleService: utils.newHttpService(appName + '-console', selectorLabels),  
    piholeDnsService: utils.newDnsService(appName + '-dns', selectorLabels, cluster.ipv4.pihole),

    piholeConsoleRoutes: cluster.newGatewayRoutes(self.piholeConsoleService, piholeAppConfig) + {
      httpRoute+: {
        spec+: {
          rules+: [{
            matches: [{ path: { type: 'Exact', value: '/' } }],
            filters: [{
              type: 'RequestRedirect',
              requestRedirect: {
                path: { type: 'ReplaceFullPath', replaceFullPath: '/admin' },
                statusCode: 302,
              },
            }],
          }],
        },
      },
    },

    ##
    # This DaemonSet exists to "pre-pull" the Pi-hole image on all nodes. I do this because my nodes are actually relying
    # on Pi-hole for their DNS; on pod restart, if the image isn't present, the node tries to pull it and fails because
    # DNS is now down. Pre-pulling the image on all nodes avoids this problem.
    #
    # When updating Pi-hole to a new image, this DaemonSet needs to be updated before updating the Pi-hole Deployment.
    # 
    # Mostly doing this because I want the DNS data of my home network in one place. Eventually I may look into pulling
    # the data into Grafana or something instead; then I may be able to run Pi-hole stateless with multiple replicas.
    ##
    local prepullInitContainer = container.new(appName + '-image', prepullImage) +
      // Override the image command to just immediately exit successfully
      container.withCommand(['sh', '-c', "'true'"]),
    // Daemonset uses the "pause" container to keep it running without consuming resources. 
    // This is because the restart policy of DaemonSets is "Always" and can't be changed
    prepullDaemonSet: daemonSet.new('prepuller', [container.new('pause', 'k8s.gcr.io/pause')], {name: 'prepuller'}) +
      daemonSet.spec.template.spec.withInitContainers([prepullInitContainer]),
  },
}
