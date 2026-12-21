{
  'cert-manager': {
    name: 'cert-manager',
    repo: 'https://charts.jetstack.io',
    version: 'v1.20.5',
  },
  metallb: {
    name: 'metallb',
    repo: 'https://metallb.github.io/metallb',
    version: '0.15.2',
  },
  'mongodb-operator': {
    name: 'community-operator',
    repo: 'https://mongodb.github.io/helm-charts',
    version: '0.13.0',
  },
  'csi-driver-nfs': {
    name: 'csi-driver-nfs',
    repo: 'https://kubernetes-csi.github.io/csi-driver-nfs',
    version: '4.13.4',
  },
  gitea: {
    name: 'gitea',
    repo: 'https://dl.gitea.com/charts',
    version: '9.5.1',
  },
  'envoy-gateway': {
    name: 'gateway-helm',
    oci: 'oci://docker.io/envoyproxy/gateway-helm',
    version: 'v1.9.5',
  },
  reloader: {
    name: 'reloader',
    repo: 'https://stakater.github.io/stakater-charts',
    version: '2.2.21',
  },
  'rook-ceph': {
    name: 'rook-ceph',
    repo: 'https://charts.rook.io/release',
    version: 'v1.18.6',
  },
  'tailscale-operator': {
    name: 'tailscale-operator',
    repo: 'https://pkgs.tailscale.com/helmcharts',
    version: '1.102.4',
  },
}
