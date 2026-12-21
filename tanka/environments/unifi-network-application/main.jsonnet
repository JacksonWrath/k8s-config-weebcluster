local k = import 'k.libsonnet';
local helm = import 'k3s-helm.libsonnet';
local private = import 'libsonnet-secrets/rewt.libsonnet';
local mongodb = import 'mongodb.libsonnet';
local utils = import 'utils.libsonnet';
local weebcluster = import 'weebcluster.libsonnet';
local gatewayApi = (import 'gateway-api.libsonnet').gateway.v1;

// k8s resources aliases
local service = k.core.v1.service;
local container = k.core.v1.container;
local containerPort = k.core.v1.containerPort;
local pvc = k.core.v1.persistentVolumeClaim;
local volume = k.core.v1.volume;
local volumeMount = k.core.v1.volumeMount;
local deployment = k.apps.v1.deployment;

// Environment definitions
local envName = 'unifiNetworkApplication';
local namespace = 'unifi-network-application';
local useLocalBackendCA = weebcluster.name == 'miniweeb';

// App configs
local appConfig = weebcluster.defaultAppConfig {
  appName: namespace,
  image: weebcluster.images.unifiNetworkApplication.image,
  configVolSize: '20Gi',
  subdomain: 'junko',
};
local mongodbVersion = '7.0.12';  // Make sure the Unifi application supports the new version before upgrading
local externalIP = '10.2.69.20';
local labels = {
  app: appConfig.appName,
};
local certificateVolume = 'backend-certificate';
local installBackendKeystore = |||
  keystore=/config/data/keystore
  test -s /backend-tls/keystore.jks
  mkdir -p /config/data
  temporary_keystore=$(mktemp "$keystore.XXXXXX")
  trap 'rm -f "$temporary_keystore"' EXIT
  install -m 0600 /backend-tls/keystore.jks "$temporary_keystore"
  mv -f "$temporary_keystore" "$keystore"
|||;
local backendTls = {
  hostname: appConfig.subdomain + '.' + weebcluster.domain,
  secretName: 'unifi-backend-tls',
  secretLabel: 'app.kubernetes.io/name',
};
local backendCAName = 'unifi-backend-ca';
local bootstrapIssuerName = backendCAName + '-bootstrap';

// MongoDB configs
local mongodbHostname = 'unifi-db';
local dbUsername = 'unifi';
local dbName = 'unifi';
local fqdnSuffix = '.' + namespace + '.svc.cluster.local';
local containerEnvMap = {
  // It's real dumb that some of these aren't just defaulted in the image.
  // It HAS to have all of these environment variables explicitly set.
  MONGO_USER: dbUsername,
  MONGO_HOST: mongodbHostname + '-svc' + fqdnSuffix,  // MongoDB Operator sets this; doesn't appear to be configurable
  // MONGO_PORT: '27017', // not used in SRV connection string
  MONGO_DBNAME: dbName,
  // MONGO_PASS must also be set; I have it provided with a Secret below
  MONGO_AUTHSOURCE: 'admin',
  TZ: 'Etc/UTC',
  PUID: '912',
  GUID: '912',
};

// Environment definition
local unifiNetworkApplicationEnv = {
  namespace: k.core.v1.namespace.new(namespace),

  mongodbReplicaSet: mongodb.newReplicaSet(mongodbHostname, mongodbVersion, dbUsername, dbName),
  mongodbRbac: mongodb.createDatabaseRole(),

  // This Secret serves two purposes; the mongodb replica set uses this to set the user password, and the
  // pod container for the network application gets that password to use in the environment variables. It's only used on
  // first run of each of these, so it could be deleted after that, but I don't bother.
  //
  // It looks like this:
  //
  // apiVersion: v1
  // kind: Secret
  // metadata:
  //   name: unifi-password
  // type: Opaque
  // stringData:
  //   password: <db-password-here>
  //   MONGO_PASS: <db-password-here>
  local firstRunSecretName = dbUsername + '-password',
  firstRunSecret: k.core.v1.secret.new(firstRunSecretName, utils.stringDataEncode(private.unifi.secretStringData)),

  configVolume: utils.newConfigVolume(appConfig.configVolSize, weebcluster.defaultStorageClass, labels) {
    configPVC+: pvc.metadata.withLabelsMixin({
      'backup.restic.io/enabled': 'true',
    }),
  },
  systemProperties: {
    local configMapData = { 'system.properties': importstr 'system.properties' },
    configMap: k.core.v1.configMap.new('system-properties', configMapData),
    volume:: k.core.v1.volume.fromConfigMap(self.configMap.metadata.name, self.configMap.metadata.name),
    volumeMount:: k.core.v1.volumeMount.new(self.volume.configMap.name, '/defaults'),
  },

  [if useLocalBackendCA then 'localBackendCA']: {
    bootstrapIssuer: {
      apiVersion: 'cert-manager.io/v1',
      kind: 'Issuer',
      metadata: { name: bootstrapIssuerName },
      spec: { selfSigned: {} },
    },
    caCertificate: {
      apiVersion: 'cert-manager.io/v1',
      kind: 'Certificate',
      metadata: { name: backendCAName },
      spec: {
        secretName: backendCAName,
        commonName: backendCAName,
        isCA: true,
        duration: '8760h',
        // Renew at least one leaf certificate lifetime before the CA expires.
        renewBefore: '2160h',
        issuerRef: { group: 'cert-manager.io', kind: 'Issuer', name: bootstrapIssuerName },
      },
    },
    caIssuer: {
      apiVersion: 'cert-manager.io/v1',
      kind: 'Issuer',
      metadata: { name: backendCAName },
      spec: { ca: { secretName: backendCAName } },
    },
  },

  certificateRenewal: {
    certificate: {
      apiVersion: 'cert-manager.io/v1',
      kind: 'Certificate',
      metadata: { name: backendTls.secretName },
      spec: {
        secretName: backendTls.secretName,
        secretTemplate: {
          labels: { [backendTls.secretLabel]: backendTls.secretName },
        },
        dnsNames: [backendTls.hostname],
        issuerRef: {
          group: 'cert-manager.io',
          kind: if useLocalBackendCA then 'Issuer' else 'ClusterIssuer',
          name: if useLocalBackendCA then backendCAName else 'letsencrypt',
        },
        keystores: {
          jks: {
            create: true,
            alias: 'unifi',
            // The pinned LinuxServer image uses this built-in keystore password.
            password: 'aircontrolenterprise',
          },
        },
      },
    },
    reloader: helm.newHelmChart({
      chartId: 'reloader',
      targetNamespace: namespace,
      values: {
        reloader: {
          watchGlobally: false,
          ignoreConfigMaps: true,
          reloadOnCreate: true,
          syncAfterRestart: true,
          // A content hash avoids restarting UniFi for unchanged data on a relist.
          reloadStrategy: 'env-vars',
          resourceLabelSelector: '%s=%s' % [backendTls.secretLabel, backendTls.secretName],
        },
      },
    }),
  },

  stunPort:: containerPort.newNamedUDP(3478, 'stun'),
  discoveryPort:: containerPort.newNamedUDP(10001, 'discovery'),
  deviceComPort:: containerPort.newNamed(8080, 'device-com'),
  syslogPort:: containerPort.newNamedUDP(5514, 'syslog'),
  guestHttpPort:: containerPort.newNamed(8880, 'guest-http'),
  guestHttpsPort:: containerPort.newNamed(8843, 'guest-https'),

  unifiContainer:: utils.newHttpContainer(appConfig.appName, appConfig.image, 8443)  // 8443 is the admin UI
                   + container.withPortsMixin([
                     self.stunPort,
                     self.discoveryPort,
                     self.deviceComPort,
                     self.syslogPort,
                     self.guestHttpPort,
                     self.guestHttpsPort,
                   ])
                   // This env is technically only needed on first run of the container.
                   + container.withEnvFrom(k.core.v1.envFromSource.secretRef.withName(firstRunSecretName))
                   + container.withEnvMap(containerEnvMap)  // withEnvMap uses withEnvMixin so it's an append, not override
                   + container.withVolumeMounts([
                     self.configVolume.volumeMount,
                     self.systemProperties.volumeMount,
                   ]),

  unifiDeployment: utils.newSinglePodDeployment(appConfig.appName, self.unifiContainer, labels)
                   + deployment.spec.template.spec.withVolumes([
                     self.configVolume.volume,
                     self.systemProperties.volume,
                   ])
                   + deployment.metadata.withAnnotationsMixin({
                     'secret.reloader.stakater.com/reload': backendTls.secretName,
                   })
                   + deployment.spec.template.spec.withVolumesMixin([
                     volume.withName(certificateVolume)
                     + volume.secret.withSecretName(backendTls.secretName)
                     + volume.secret.withDefaultMode(256)  // 0400
                     + volume.secret.withItems([
                       { key: 'keystore.jks', path: 'keystore.jks' },
                     ]),
                   ])
                   + deployment.spec.template.spec.withInitContainers([
                     container.new('install-backend-keystore', appConfig.image)
                     + container.withCommand(['/bin/sh', '-ec', installBackendKeystore])
                     + container.withVolumeMounts([
                       self.configVolume.volumeMount,
                       volumeMount.new(certificateVolume, '/backend-tls', true),
                     ]),
                   ]),

  unifiService: utils.newServiceFromContainerPorts(appConfig.appName, labels, self.unifiContainer.ports)
                + service.spec.withType('LoadBalancer')
                + service.spec.withExternalTrafficPolicy('Local')
                + service.metadata.withAnnotations({ 'metallb.universe.tf/loadBalancerIPs': externalIP }),

  unifiGatewayRoutes:
    weebcluster.newGatewayRoutes(self.unifiService, appConfig) + {
      local validation = gatewayApi.backendTLSPolicy.spec.validation,
      backendTLSPolicy: gatewayApi.backendTLSPolicy.new(backendTls.secretName) +
                        gatewayApi.backendTLSPolicy.spec.withTargetRefs([
                          { group: '', kind: 'Service', name: appConfig.appName, sectionName: 'http' },
                        ]) +
                        validation.withHostname(backendTls.hostname) +
                        (if useLocalBackendCA then validation.withCaCertificateRefs([
                           { group: '', kind: 'Secret', name: backendTls.secretName },
                         ]) else validation.withWellKnownCACertificates('System')),
    },
};

weebcluster.newTankaEnv(envName, namespace, unifiNetworkApplicationEnv)
