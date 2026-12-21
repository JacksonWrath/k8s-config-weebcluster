local kube = import 'k.libsonnet';
local weebcluster = import 'weebcluster.libsonnet';

// API object aliases
local container = kube.core.v1.container;
local podTemplateSpec = kube.apps.v1.deployment.spec.template.spec;
local pvc = kube.core.v1.persistentVolumeClaim;

local envName = 'filebrowser';
local namespace = 'filebrowser';

local appConfig = {
  appName: 'filebrowser',
  exposure: 'private',
  useStagingCertIssuer: true,
  image: weebcluster.images.filebrowser.image,
  subdomain: 'asuna-fb',
  configVolSize: '1Gi',
  httpPortNumber: 80,
};

local filebrowserEnvironment = {
  namespace: kube.core.v1.namespace.new(namespace),

  // NFS Volume for YoRHa
  yorhaVol: weebcluster.newNfsVolume(appConfig.appName, 'YoRHa', ''),

  // Application
  filebrowserApp: weebcluster.newStandardApp(appConfig) {
    local envMap = {
      FB_DATABASE: '/config/filebrowser.db',
      FB_ROOT: '/data',
    },

    configVolume+: {
      configPVC+: pvc.metadata.withLabelsMixin({
        'backup.restic.io/enabled': 'true',
      }),
    },

    container+::
      container.withEnvMap(envMap) +
      container.withVolumeMountsMixin([
        filebrowserEnvironment.yorhaVol.volumeMount {
          mountPath: '/data/YoRHa',
          readOnly: false,
        },
      ]),

    deployment+:
      podTemplateSpec.withVolumesMixin([filebrowserEnvironment.yorhaVol.volume]) +
      podTemplateSpec.securityContext.withRunAsUser(1000) +
      podTemplateSpec.securityContext.withRunAsGroup(1000) +
      podTemplateSpec.securityContext.withFsGroup(1000),
  },
};

weebcluster.newTankaEnv(envName, namespace, filebrowserEnvironment)
