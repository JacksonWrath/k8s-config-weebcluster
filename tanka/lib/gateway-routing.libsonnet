local api = (import 'gateway-api.libsonnet').gateway.v1;
local eg = (import 'envoy-gateway.libsonnet').gateway.v1alpha1;
{
  local routing = self,
  httpAllowedRoutes: { namespaces: { from: 'Same' }, kinds: [{ group: 'gateway.networking.k8s.io', kind: 'HTTPRoute' }] },
  gatewayRef(gateway):: {
    group: 'gateway.networking.k8s.io',
    kind: 'Gateway',
    name: gateway.name,
    namespace: gateway.namespace,
  },
  httpParent(gateway):: routing.gatewayRef(gateway) + { sectionName: 'http' },
  tcpRoutes(gateway, name, port, backendRef):: {
    listenerSet: api.listenerSet.new(name) + {
      spec: {
        parentRef: routing.gatewayRef(gateway),
        listeners: [{
          name: name,
          port: port,
          protocol: 'TCP',
          allowedRoutes: {
            kinds: [{ group: 'gateway.networking.k8s.io', kind: 'TCPRoute' }],
            namespaces: { from: 'Same' },
          },
        }],
      },
    },
    route: api.tcpRoute.new(name) +
           api.tcpRoute.spec.withParentRefs([{
             group: 'gateway.networking.k8s.io',
             kind: 'ListenerSet',
             name: name,
             sectionName: name,
           }]) +
           api.tcpRoute.spec.withRules([{ backendRefs: [backendRef] }]),
  },
  hostnames(config):: [config.subdomain + '.' + domain for domain in config.primaryDomains],
  secretName(config):: config.routeName + '-tls',
  listenerParent(config, index):: {
    group: 'gateway.networking.k8s.io',
    kind: 'ListenerSet',
    name: config.routeName,
    sectionName: 'https-' + config.routeName + '-' + std.toString(index),
  },
  httpRoute(service, config, servicePortName='http')::
    assert std.member(['private', 'public'], config.exposure) : 'Unknown Envoy exposure';
    local ports = [p.port for p in service.spec.ports if p.name == servicePortName];
    local serviceNamespace = std.get(service.metadata, 'namespace', null);
    assert std.length(ports) == 1 && std.isNumber(ports[0]) : 'Resolve exactly one numeric HTTP Service port';
    api.httpRoute.new(config.routeName) +
    api.httpRoute.spec.withHostnames(routing.hostnames(config)) +
    api.httpRoute.spec.withParentRefs(
      if config.tlsEnabled then [
        routing.listenerParent(config, i)
        for i in std.range(0, std.length(routing.hostnames(config)) - 1)
      ] else [routing.httpParent(config.gateway)]
    ) +
    api.httpRoute.spec.withRules([{
      matches: [{ path: { type: 'PathPrefix', value: config.pathPrefix } }],
      backendRefs: [{
        name: service.metadata.name,
        // Omit local references so they inherit the actual route namespace.
        [if serviceNamespace != null && serviceNamespace != '' then 'namespace']: serviceNamespace,
        port: ports[0],
      }],
      // Disable the overall deadline for uploads and downloads.
      timeouts: { request: '0s', backendRequest: '0s' },
    }]),
  httpRedirect(config)::
    assert config.tlsEnabled;
    // Exact-host solver routes shadow a wildcard virtual host. Generate this
    // default for every TLS app so ordinary HTTP still redirects during ACME.
    api.httpRoute.new(config.routeName + '-http') +
    api.httpRoute.spec.withHostnames(routing.hostnames(config)) +
    api.httpRoute.spec.withParentRefs([routing.httpParent(config.gateway)]) +
    api.httpRoute.spec.withRules([{
      matches: [{ path: { type: 'PathPrefix', value: '/' } }],
      filters: [{ type: 'RequestRedirect', requestRedirect: { scheme: 'https', statusCode: 301 } }],
    }]),
  accessPolicy(config)::
    assert std.member(['private', 'public'], config.exposure) : 'Unknown Envoy exposure';
    // This is the app's complete authorization policy. Extend this object for
    // JWT/CORS/etc. instead of adding a competing policy that replaces it.
    eg.securityPolicy.new(config.routeName + '-access') +
    eg.securityPolicy.spec.withTargetRefs([
      { group: 'gateway.networking.k8s.io', kind: 'HTTPRoute', name: config.routeName },
    ]) + {
      spec+: {
        authorization: if config.exposure == 'public' then { defaultAction: 'Allow' } else {
          defaultAction: 'Deny',
          rules: [{ name: 'private-clients', action: 'Allow', principal: { clientCIDRs: config.privateClientCidrs } }],
        },
      },
    },
  httpRedirectAccessPolicy(config)::
    assert config.tlsEnabled;
    eg.securityPolicy.new(config.routeName + '-http-public') +
    eg.securityPolicy.spec.withTargetRefs([
      { group: 'gateway.networking.k8s.io', kind: 'HTTPRoute', name: config.routeName + '-http' },
    ]) +
    eg.securityPolicy.spec.authorization.withDefaultAction('Allow'),
  listenerSet(config, clusterIssuer)::
    assert config.tlsEnabled;
    assert std.member(['private', 'public'], config.exposure) : 'Unknown Envoy exposure';
    api.listenerSet.new(config.routeName) +
    api.listenerSet.metadata.withAnnotations({ 'cert-manager.io/cluster-issuer': clusterIssuer }) + {
      spec: {
        parentRef: routing.gatewayRef(config.gateway),
        listeners: [
          {
            name: routing.listenerParent(config, i).sectionName,
            hostname: routing.hostnames(config)[i],
            protocol: 'HTTPS',
            port: 443,
            tls: { mode: 'Terminate', certificateRefs: [{ group: '', kind: 'Secret', name: routing.secretName(config) }] },
            allowedRoutes: routing.httpAllowedRoutes,
          }
          for i in std.range(0, std.length(routing.hostnames(config)) - 1)
        ],
      },
    },
}
