local homelab = import 'homelab.libsonnet';
{
  generateZones(dnsIp, gatewayIp):: {
    [domain]: |||
      $TTL 60 ; 1 minute
      @   SOA  %(fqdn)s. root.%(fqdn)s. (
            17  ; serial
            60  ; refresh (1 minute)
            60  ; retry (1 minute)
            60  ; expire (1 minute)
            60  ; minimum (1 minute)
          )
          NS      ns1.%(fqdn)s.

      @     A       %(gateway)s
      *     CNAME   %(fqdn)s.
      ns1   A       %(ns1)s
      $INCLUDE /var/bind/zones-static/%(fqdn)s.static
    ||| % {
      fqdn: domain,
      ns1: dnsIp,
      gateway: gatewayIp,
    }
    for domain in homelab.allDomains
  },
}
