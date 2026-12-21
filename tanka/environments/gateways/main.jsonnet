local routing = import 'gateway-routing.libsonnet';
local cluster = import 'weebcluster.libsonnet';
local api = (import 'gateway-api.libsonnet').gateway.v1;
local eg = (import 'envoy-gateway.libsonnet').gateway.v1alpha1;
local gateway = cluster.gateway;
// Applications opt in by selecting this Gateway from their own namespace.
local allNamespaces = { from: 'All' };
local target = [{ group: 'gateway.networking.k8s.io', kind: 'Gateway', name: gateway.name }];
local privateClients = { name: 'private-clients', action: 'Allow', principal: { clientCIDRs: cluster.privateClientCidrs } };

cluster.newTankaEnv('gateways', gateway.namespace, {
  gatewayClass: api.gatewayClass.new(gateway.className) +
                api.gatewayClass.spec.withControllerName('gateway.envoyproxy.io/gatewayclass-controller'),
  proxy: eg.envoyProxy.new(gateway.name) +
         eg.envoyProxy.spec.withMergeGateways(false) + {
    spec+: { provider: { type: 'Kubernetes', kubernetes: {
      envoyDeployment: { replicas: 1 },
      envoyService: {
        type: 'LoadBalancer',
        externalTrafficPolicy: 'Local',
        annotations: { 'metallb.io/loadBalancerIPs': cluster.ipv4.gateway },
      },
    } } },
  },
  gateway: api.gateway.new(gateway.name) +
           api.gateway.spec.withGatewayClassName(gateway.className) +
           api.gateway.spec.infrastructure.parametersRef.withGroup('gateway.envoyproxy.io') +
           api.gateway.spec.infrastructure.parametersRef.withKind('EnvoyProxy') +
           api.gateway.spec.infrastructure.parametersRef.withName(gateway.name) +
           { spec+: { allowedListeners: { namespaces: allNamespaces } } } +
           api.gateway.spec.withListeners([
             { name: 'http', protocol: 'HTTP', port: 80, allowedRoutes: routing.httpAllowedRoutes { namespaces: allNamespaces } },
           ]),
  // Fallback for every hostname. TLS apps also get automatic
  // exact-host redirects so cert-manager's host-specific routes cannot hide it.
  httpRedirect: api.httpRoute.new('http-redirect') +
                api.httpRoute.metadata.withNamespace(gateway.namespace) +
                api.httpRoute.spec.withParentRefs([routing.httpParent(gateway)]) +
                api.httpRoute.spec.withRules([{
                  matches: [{ path: { type: 'PathPrefix', value: '/' } }],
                  filters: [{ type: 'RequestRedirect', requestRedirect: { scheme: 'https', statusCode: 301 } }],
                }]),
  httpRedirectPublic: eg.securityPolicy.new('http-redirect-public') +
                      eg.securityPolicy.spec.withTargetRefs([
                        { group: 'gateway.networking.k8s.io', kind: 'HTTPRoute', name: 'http-redirect' },
                      ]) +
                      eg.securityPolicy.spec.authorization.withDefaultAction('Allow'),
  acmeHttp01Public: eg.securityPolicy.new('acme-http01-public') +
                    eg.securityPolicy.spec.withTargetRefs([
                      { group: 'gateway.networking.k8s.io', kind: 'Gateway', name: gateway.name, sectionName: 'http' },
                    ]) +
                    eg.securityPolicy.spec.authorization.withDefaultAction('Deny') +
                    eg.securityPolicy.spec.authorization.withRules([
                      privateClients,
                      {
                        name: 'public-http01',
                        action: 'Allow',
                        principal: { clientCIDRs: ['0.0.0.0/0', '::/0'] },
                        operation: { methods: ['GET'], path: { type: 'PathPrefix', value: '/.well-known/acme-challenge/' } },
                      },
                    ]),
  clientAddress: eg.clientTrafficPolicy.new('primary-client-address') +
                 eg.clientTrafficPolicy.spec.withTargetRefs(target) +
                 // Explicit connection peer; an XFF policy (even zero hops) installs an
                 // original-IP detection extension in v1.9.3. Keep that extension absent.
                 eg.clientTrafficPolicy.spec.clientIPDetection.withDirectSourceIP({}),
  privateNetworks: eg.securityPolicy.new('primary-private-networks') +
                   eg.securityPolicy.spec.withTargetRefs(target) +
                   eg.securityPolicy.spec.authorization.withDefaultAction('Deny') +
                   eg.securityPolicy.spec.authorization.withRules([privateClients]),
})
