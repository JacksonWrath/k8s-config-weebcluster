# Application routing

Use this guide when adding an endpoint or changing routing, access, certificates,
or Gateway dependencies. For rollout order, live checks, and rollback, see
[Operational guidance](operational-guidance.md).

## Choose a routing helper

Keep the routes in the application environment. Import `weebcluster.libsonnet`
for the selected cluster and use the [cluster helpers](../tanka/lib/cluster-base.libsonnet).

| Application | How to attach it |
| --- | --- |
| Standard HTTP workload | Use `weebcluster.newStandardApp(appConfig)`. It creates the Service and Envoy routes together. |
| Existing HTTP Service, including one managed by a chart or operator | Use `weebcluster.newGatewayRoutes(service, appConfig, servicePortName='http')`. Disable any chart-generated Ingress. |
| Raw TCP service | Import `gateway-routing.libsonnet` as `routing` and use `routing.tcpRoutes(weebcluster.gateway, name, listenerPort, backendRef)`. Check that the listener port is free on the shared Gateway. |

Both HTTP helpers use [`routeName`](../tanka/lib/utils.libsonnet) for the
HTTPRoute, ListenerSet, related policies, and the `<routeName>-tls` Secret.
It defaults to `appName`. Keep it stable when renaming an application to
preserve existing resource names.

### Example for a chart-managed Service

Use the actual Service object when available. If Helm creates it, check the
pinned chart's rendered name and port, then pass just those fields to the helper.
This example returns the routes to include in the environment. The local object
does not create a second Service.

```jsonnet
local weebcluster = import 'weebcluster.libsonnet';
local appConfig = {
  appName: 'example',
  subdomain: 'example',
};
local backend = {
  metadata: { name: 'example-web' },
  spec: { ports: [{ name: 'web', port: 8080 }] },
};

{
  routes: weebcluster.newGatewayRoutes(backend, appConfig, servicePortName='web'),
}
```

The HTTP helper resolves exactly one named Service port. Backend references
use its numeric `port`, even when the Pod listens on a different `targetPort`.
For TCP, pass a backend such as `{ name: 'example-stream', port: 9000 }`.
If TCP and UDP share a port number, a TCP-only Service selecting the same Pods
keeps the backend unambiguous.

## Ownership and access

- The [controller environment](../tanka/environments/envoy-gateway/controller/main.jsonnet)
  owns the shared namespace. The [gateways environment](../tanka/environments/gateways/main.jsonnet)
  owns the GatewayClass, Gateway, EnvoyProxy, shared policies, and HTTP fallback.
  Configure the generated LoadBalancer Service through the EnvoyProxy.
- The shared Gateway accepts [ListenerSets](https://gateway-api.sigs.k8s.io/guides/user-guides/listener-set/)
  from all namespaces. Its HTTP listener also accepts HTTPRoutes from all
  namespaces, including temporary certificate solver routes. Review who can
  create these resources when granting namespace permissions.
- Applications own their routes and policies. The [routing library](../tanka/lib/gateway-routing.libsonnet)
  names the Gateway namespace explicitly. Each application's ListenerSet accepts
  routes only from its own namespace. Keep Services and TLS Secrets there too.
  Omit the namespace on local references where the API defaults it.
- HTTP access defaults to `exposure: 'private'`. Set `exposure: 'public'` only
  for an intentionally public backend. Both use the same proxy. A private name
  can resolve, complete TLS, and redirect HTTP while Envoy denies backend access.
  TCP routes rely on the Gateway-wide `SecurityPolicy` and require separate checks.
- Extend the generated `accessPolicy` when adding authentication or CORS.
  Preserve its authorization rules. Check [SecurityPolicy precedence](https://gateway.envoyproxy.io/v1.9/concepts/gateway_api_extensions/security-policy/)
  before adding another policy. A more specific policy can replace inherited
  restrictions. Test an allowed client and a denied client after the change.

## TLS and HTTP-01

Weebcluster normally terminates HTTPS on application ListenerSets. Miniweeb
defaults to HTTP routes on the shared HTTP listener. Check the generated names
for every `primaryDomains` entry and render both profiles for shared changes.

1. For TLS apps the helper annotates the ListenerSet with the selected issuer.
   [cert-manager discovery](https://cert-manager.io/v1.20-docs/usage/gateway/#enabling-listenerset-support)
   creates the Certificate from the listener hostnames and Secret references.
   Avoid a competing Certificate for the same Secret. Check `useStagingCertIssuer`
   before expecting a publicly trusted chain.
2. The [ClusterIssuer manifests](../tanka/environments/cert-manager/cluster-issuers/)
   are managed separately from the [cert-manager chart](../tanka/environments/cert-manager/main.jsonnet).
   If the Gateway name, namespace, or HTTP listener changes, check both issuers'
   solver parents. The shared HTTP policy allows public challenge GETs. Keep
   that exception separate from application access.
3. Keep the generated per-host redirects as well as the shared fallback. A
   host-specific solver route can shadow the wildcard. During an active challenge
   verify that the exact token GET returns the expected body without a redirect
   and ordinary HTTP still redirects for that TLS host.
4. For an HTTPS upstream, configure `BackendTLSPolicy` for the correct Service
   port, hostname, and trust source. Check how the workload reloads renewed
   credentials. Test the backend's served certificate and the client-facing
   certificate independently.

## Test application behavior

Choose checks that exercise the application's protocol. A successful landing
page only verifies that request.

| Workload | What to verify |
| --- | --- |
| Uploads and streaming | Check large and chunked transfers, progress before the upload finishes, cancellation, seeking, and long sessions. Review buffering, overall deadlines, and idle limits separately. |
| WebSockets | Verify the upgrade and sustained bidirectional messages through the proxy. |
| Signed object requests | Exercise signed reads and writes with escaped or repeated slashes. Check path normalization if signatures fail. |
| TCP | Confirm the published port, ready endpoints, application handshake or data delivery, and allowed and denied sources. |

## Upgrade the routing stack

1. Compare the controller and cert-manager pins in [charts.libsonnet](../tanka/lib/charts.libsonnet)
   with the CRD sources in [jsonnetfile.json](../tanka/jsonnetfile.json).
   Check the [Gateway API](../tanka/lib/gateway-api.libsonnet) and
   [Envoy](../tanka/lib/envoy-gateway.libsonnet) constructor imports against the
   runtime schemas. A generated constructor alone cannot establish cluster support.
2. For dependency changes run `jb install` from `tanka/` and review the lock
   file. Check served and stored API versions before removing a version or
   switching CRD channels. Validate rendered resources against the selected
   schemas and check the chart's ListenerSet flags and permissions.
3. Keep [the CRD environment](../tanka/environments/envoy-gateway/crds/main.jsonnet)
   as the sole owner of Gateway API and Envoy CRDs and the upgrade safeguards.
   Leave CRD installation disabled in the controller chart. On a fresh install,
   wait for CRDs to be established before starting controllers that discover
   them. Verify controller readiness and Gateway programming before relying on
   application routes. For upgrades, check the release-specific sequence first.
