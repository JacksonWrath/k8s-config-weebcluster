{
  images: {
    cnpgPostgres: {
      followTag: '17',
      image: 'ghcr.io/cloudnative-pg/postgresql:17.2',
    },
    filebrowser: {
      followTag: 'v2',
      image: 'filebrowser/filebrowser:v2',
    },
    gluetun: {
      followTag: 'v3',
      image: 'qmcgaw/gluetun:v3.41.1',
    },
    grafana: {
      followTag: 'latest',
      image: 'grafana/grafana:12.2.1',
    },
    graphite_exporter: {
      followTag: 'latest',
      image: 'prom/graphite-exporter:v0.16.0',
    },
    immich: {
      followTag: 'release',
      image: 'ghcr.io/immich-app/immich-server:v1.123.0',
    },
    immichML: {
      followTag: 'release',
      image: 'ghcr.io/immich-app/immich-machine-learning:v1.123.0',
    },
    immichPostgres: {
      followTag: '16-v0.3.0',
      image: 'ghcr.io/tensorchord/cloudnative-pgvecto.rs:16.5-v0.3.0',
    },
    kube_state_metrics: {
      followTag: 'v2.12.0',
      image: 'registry.k8s.io/kube-state-metrics/kube-state-metrics:v2.17.0',
    },
    node_exporter: {
      followTag: 'latest',
      image: 'prom/node-exporter:v1.10.2',
    },
    pihole: {
      followTag: 'latest',
      image: 'pihole/pihole:2024.07.0',
      prepullImage: 'pihole/pihole:2025.11.0',
    },
    plex: {
      followTag: 'latest',
      image: 'plexinc/pms-docker:1.43.6.11212-fa660d0cd',
    },
    port_updater: {
      followTag: 'latest',
      image: 'ghcr.io/jacksonwrath/gluetun-qbt-port-updater:v1.0.3',
    },
    promtail: {
      followTag: 'latest',
      image: 'grafana/promtail:3.4.2',
    },
    prowlarr: {
      followTag: 'release',
      image: 'ghcr.io/hotio/prowlarr:release-2.7.0.5723',
    },
    qbittorrent: {
      followTag: 'release',
      image: 'ghcr.io/hotio/qbittorrent:release-5.3.0',
    },
    radarr: {
      followTag: 'release',
      image: 'ghcr.io/hotio/radarr:release-6.4.4.10685',
    },
    redis: {
      followTag: '6-alpine',
      image: 'redis:6.2.16-alpine',
    },
    resticK8sBackup: {
      followTag: 'master',
      image: 'ghcr.io/jacksonwrath/restic-k8s-backup@sha256:3b7b5dd38ec354d28dc3215c3403bb74316feb52f4a36452e95be04ca3701705',
    },
    resticK8sBackupMetricsExporter: {
      followTag: 'master',
      image: 'ghcr.io/jacksonwrath/restic-k8s-backup-metrics-exporter@sha256:3612873d9345ef273f5b5f0e063d2569d8fdd3bf6d38d69a6060a4a01594355c',
    },
    sonarr: {
      followTag: 'release',
      image: 'ghcr.io/hotio/sonarr:release-4.0.20.3014',
    },
    tautulli: {
      followTag: 'latest',
      image: 'tautulli/tautulli:v2.18.2',
    },
    ubuntu: {
      followTag: 'noble',
      image: 'ubuntu:noble-20251001',
    },
    unifiNetworkApplication: {
      followTag: 'latest',
      image: 'linuxserver/unifi-network-application:version-v9.5.21',
    },
  },
}
