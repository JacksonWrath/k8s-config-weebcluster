local homelab = import 'homelab.libsonnet';
local backup = import 'jsonnet/backup.libsonnet';
local kube = import 'k.libsonnet';
local private = import 'libsonnet-secrets/rewt.libsonnet';
local weebcluster = import 'weebcluster.libsonnet';

local envName = 'restic-k8s-backup';
local namespace = 'restic-k8s-backup';

local primaryNfs = homelab.nfs.currentPrimary;

local backupConfig = {
  namespace: namespace,
  nfsServer: primaryNfs.server,
  nfsPath: primaryNfs.shares.backups,
  nfsSubpath: '/restic-k8s-backup',
  snapshotClass: if std.objectHas(weebcluster, 'snapshotClass') then weebcluster.snapshotClass else 'csi-hostpath-snapclass',
  clusterName: weebcluster.name,
  image: weebcluster.images.resticK8sBackup.image,
  timeZone: std.get(weebcluster, 'timezone', ''),
  // Snapshot times lag the nightly wake, so a full 24h interval can skip the next night.
  backupInterval: '22h',
  verificationInterval: '720h',  // 30 days
  workerActiveDeadline: '6h',
  maxWorkers: 4,
  metrics: {
    enabled: true,
    image: weebcluster.images.resticK8sBackupMetricsExporter.image,
    serviceMonitor: { enabled: true },
  },
};

local backupEnvironment = {
  namespace: kube.core.v1.namespace.new(namespace),

  secret: kube.core.v1.secret.new('restic-repository-password', {})
          + kube.core.v1.secret.withStringData({
            password: private.resticBackups.repoPassword,
          }),

  orchestrator: backup.backupOrchestrator(backupConfig),
};

weebcluster.newTankaEnv(envName, namespace, backupEnvironment)
