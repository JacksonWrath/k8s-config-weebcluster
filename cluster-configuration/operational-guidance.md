# Operational guidance

Use this checklist for deployments, migrations, and resource retirement.
Choose the checks that apply to the change. For Gateway ownership and
protocol-specific tests, see [Application routing](application-routing.md).

Repository changes and live operations have separate scopes. Confirm who will
perform each live step and which actions are authorized. A deployment plan
does not authorize a DNS change, router change, prune, or data deletion.

## Establish a baseline and a way back

- Identify the environment, cluster, dependencies, and affected clients.
  Compare the current render with the proposed render and record any existing
  failures. For shared changes, check both Weebcluster and Miniweeb, including
  environments that are currently paused or undeployed.
- Check live ownership and behavior before a cutover. Record replica counts,
  ready endpoints, normal responses, and any intentional outages. Preserve
  paused workloads. A known failure can explain a result without proving the
  new path works.
- Define what must keep working, what interruption is acceptable, when to stop,
  and how to restore service. Identify the previous revision and save any
  required live settings absent from Git in a private location. Keep Secrets,
  raw renders, logs, addresses, and live inventories out of public documentation.
- For a migration, test one representative consumer first. When both paths can
  coexist, keep the previous one available until the replacement passes its
  checks. For an exclusive resource such as a load balancer address, plan the
  release, handoff, and recovery sequence before starting.

## Review one environment at a time

From the repository root, set `env_path` to the intended environment directory
under `tanka/environments/`. Use a private terminal for renders and diffs.

```sh
tk env list "$env_path"
tk show "$env_path"
```

Check the namespace and API server against the intended cluster. The
[cluster selector](../tanka/lib/homelab.libsonnet) controls the inline Tanka
environment. Use `kubectl --context "$context"` with the matching context for
every cluster check. If capturing a render, use `--dangerous-allow-redirect`
only with a private temporary destination. Rendered Secrets can contain
recoverable credentials.

For an authorized deployment, describe the expected changes, restarts, and
stop conditions first. Run `tk apply "$env_path"` for the whole environment
and review its interactive diff. A focused `tk show` can help investigation.
Keep the full apply review so unrelated drift stays visible. Stop on unexplained
changes to storage, credentials, exposure, workload state, or ownership.

After each apply, verify the result before moving to the next dependent step.
For a k3s HelmChart, check the release in its target namespace and the resulting
workloads as well as the HelmChart object in `helmcharts`.

## Verify what changed

| Evidence | What to check |
| --- | --- |
| Render and schema | Compare resource names, namespaces, selectors, ports, references, and policies with the baseline and the installed API schemas. |
| Offline controller translation | Inspect the generated configuration. Record synthetic backends or substituted resources so the live checks cover those assumptions. |
| Live reconciliation | Check current-generation conditions on the intended parent or controller, rollout completion, and ready endpoints. For Gateway routes, inspect `Accepted` and `ResolvedRefs` and confirm the listener is programmed. |
| Client behavior | Exercise a real operation through the intended path. Recheck unaffected consumers and verify both allowed and denied access where relevant. |

Record which checks passed, failed, or remain untested. A successful offline
translation leaves controller reconciliation, network reachability, and actual
client behavior to verify.

### Traffic and access

Before changing DNS, [pin the destination](https://curl.se/docs/manpage.html#--resolve)
while preserving the hostname for HTTP, TLS SNI, and certificate verification.
From a client with direct access, set `host` and `address` to the proposed
name and IP. Use a read-only path and confirm the reported IP matches the target.

```sh
curl --noproxy "$host" --resolve "${host}:443:${address}" --max-time 15 \
  --silent --show-error --output /dev/null \
  --write-out '%{remote_ip} %{http_code}\n' "https://$host/"
```

Check redirect destinations and application behavior separately. Repeat through
normal DNS after the switch. For source-based access, test from a permitted
network and a genuinely external network. Correlate the request with Envoy's
`downstream_remote_address` and authorization decision. Confirm that client-supplied
forwarding headers cannot turn a denial into access.

A `403` alone does not identify who denied the request. Kubernetes
[source IP preservation](https://kubernetes.io/docs/tutorials/services/source-ip/)
cannot recover an address already rewritten by an upstream router. If an
external client receives private content or its identity is ambiguous, stop
the rollout and have the authorized operator restore the last safe exposure
settings.

### DNS and configuration reloads

Increase the SOA serial in [zones.jsonnet](../tanka/environments/bind9/zones.jsonnet)
when changing zone data, including when restoring old records. The
[BIND Deployment](../tanka/environments/bind9/bind9.libsonnet) hashes only
the static zone data into its Pod template. A static change triggers a rollout.
For other configuration changes, check whether BIND needs an explicit reload.
Allow for a brief interruption when the single replica restarts.

Verify the serial and answers at the authoritative server, then through LAN
and cluster resolvers. Check public DNS separately when relevant. Account for
cached answers and test the apex, wildcard, and any explicit overrides.
For other ConfigMaps and Secrets, likewise verify that the process loaded
the new value after the update.

### Certificate issuance and renewal

Check the Certificate's owner, issuer, names, and Secret reference. A retained
Secret can keep HTTPS working while a renewal fails. When fresh issuance is
required, follow the new CertificateRequest and ACME Order through completion.
If a Challenge exists, check the [internal self-check and public validation
path](https://cert-manager.io/docs/troubleshooting/acme/) separately. A valid
Challenge can still be followed by an unsuccessful Order.

Compare the issued leaf certificate fingerprint with the one served on a fresh
connection using the intended SNI. Check expiry and chain trust too. Preserve
the existing Secret during diagnosis and avoid deleting it to trigger renewal.

## Roll back or retire the old path

**If a check fails**, pause dependent changes. Restore the previous definitions
through their owner and verify the old endpoint directly before sending clients
back. For an address handoff, verify release by the current owner before the
previous owner reclaims it. Recheck DNS, access controls, and client behavior
after rollback. Reverting Git alone cannot restore external state.

**Before retirement**, look beyond the resources being replaced. Check active
connections, TCP and UDP consumers, external clients with pinned addresses,
DNS aliases, webhooks, finalizers, and load-balancer advertisements. Allow for
cached DNS and long-lived sessions. Confirm the replacement carries real traffic.

1. Inventory intended removals by kind, namespace, name, and owner. Handle
   chart-managed resources through chart values and inspect controller owner
   references for cascading deletion. Check the impact on Certificates and
   their Secrets before removing a parent.
2. `tk apply` leaves removed resources behind. For authorized cleanup, preview
   `tk prune "$env_path" --dry-run=client` and compare against the inventory in
   both directions. [Tanka ownership labels](https://tanka.dev/garbage-collection/)
   can miss older resources or include controller-generated children. Investigate
   every omission and unexpected candidate before proceeding.
3. Stop if the preview includes retained storage or unrelated resources. Check
   the bound volume's [reclaim policy](https://kubernetes.io/docs/concepts/storage/persistent-volumes/#reclaiming).
   Deleting a PVC can also delete the backing storage. Preserve claims unless
   data removal was explicitly authorized.
4. After approved cleanup, verify the intended objects are gone, retained
   resources are intact, and no obsolete listeners, DNS records, or address
   advertisements remain. Repeat the client checks.
