// A library for stuff (mostly constants) about my homelab in general

{
  local homelab = self,
  nfs: {
    local nfs = self,
    local shares = ['media', 'YoRHa', 'LongTerm', 'immich', 'backups'],
    generate_shares(poolPath):: {
      [share]: poolPath + '/' + share
      for share in shares
    },

    currentPrimary: self.asuna,
    
    asuna: {
      server: 'asuna.' + homelab.defaultDomain,
      ipv4: '10.1.69.120',
      poolPath: '/mnt/asuna-pool/sao',
      shares: nfs.generate_shares(self.poolPath),
      totalSize: '58Ti',
    },
    kirito: {
      server: 'kirito.' + homelab.defaultDomain,
      ipv4: '10.1.69.121',
      poolPath: '/mnt/kirito-pool/sao',
      shares: nfs.generate_shares(self.poolPath),
      totalSize: '58Ti',
    },
  },
  activeClusterName: 'weebcluster',
  activeCluster: homelab.k8s[homelab.activeClusterName],

  k8s: {
    clusters: [
      self.weebcluster,
      self.miniweeb,
    ],
    weebcluster: import 'weebcluster-actual.libsonnet',
    miniweeb: import 'miniweeb.libsonnet',
  },
  defaultDomain: 'waifus.dev',
  additionalDomains: [
    // Application routes use these domains unless they override primaryDomains.
  ],
  allDomains:
    [self.defaultDomain]
    + self.additionalDomains
    + (if self.activeCluster.domain != self.defaultDomain
       then [self.activeCluster.domain]
       else []),
}
