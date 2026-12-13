# Conduit

![Version: 0.3.0](https://img.shields.io/badge/Version-0.3.0-informational?style=flat-square)  ![Type: application](https://img.shields.io/badge/Type-application-informational?style=flat-square)  ![AppVersion: v0.16.17](https://img.shields.io/badge/AppVersion-v0.16.17-informational?style=flat-square)

Conduit is a NodeJS-based Self-Hosted backend, that aims to cut down development times by providing ready-made modules that offer common functionality out of the box, and allowing maximum flexibility to add custom functionality.

This chart bootstraps a [Conduit](https://getconduit.dev/) deployment on a [Kubernetes](http://kubernetes.io) cluster using the [Helm](https://helm.sh) package manager.

## Get Repo Info

```console
helm repo add conduit-platform https://conduitplatform.github.io/helm-charts/
helm repo update
```

_See [helm repo](https://helm.sh/docs/helm/helm_repo/) for command documentation._

## Install Chart

```console
helm install [RELEASE_NAME] conduit-platform/conduit
```

_See [configuration](#configuration) below._

_See [helm install](https://helm.sh/docs/helm/helm_install/) for command documentation._

## Dependencies

By default this chart installs additional, dependent charts:

- [loki](https://github.com/grafana/loki/tree/main/production/helm/loki)

- [prometheus](https://github.com/prometheus-community/helm-charts/tree/main/charts/prometheus)

To disable the dependencies during installation, set `loki.setup` and `prometheus.setup` respectively to `false`.

_See [helm dependency](https://helm.sh/docs/helm/helm_dependency/) for command documentation._

_See also [deployment options](#Deployment-options) below._

## Uninstall Chart

```console
helm uninstall [RELEASE_NAME]
```

## Configuration

See [Customizing the Chart Before Installing](https://helm.sh/docs/intro/using_helm/#customizing-the-chart-before-installing). To see all configurable options with detailed comments, visit the chart's [values.yaml](./values.yaml), or run these configuration commands:

```console
helm show values [RELEASE_NAME]
```

## Accessing the application

You may access Conduit through the Admin panel by setting .Values.admin.enabled to true.

To expose the service you may use port forwarding (service name is `<release>-conduit-admin` unless `fullnameOverride` is set):

```console
kubectl port-forward svc/<release>-conduit-admin 8000:80
```

For more advanced options, there is also support for Ingress as well as NodePort and LoadBalancer configurations.

After reaching the UI the first time you can login with username: admin and password: admin.

## Deployment options

1. Redis (required)

a) Default Redis image. Set `.Values.redis.enabled` to `true`, for this option.

b) External Redis. Set the `.Values.externalRedis.host` and the related values (port, password etc), for this option.

c) External Redis with a full client configuration (Redis HA with Sentinel, Redis Cluster). Set `redis.enabled: false` and `externalRedis.config` (or `externalRedis.existingConfigSecret`), see [Redis HA (Sentinel)](#redis-ha-sentinel).

2. Database (required)

a) Default Mongo image. Set `.Values.mongodb.enabled` to `true`, for this option.

b) External Database, Mongo or Postgres. Set the `.Values.externalDatabase.url` along with its type, for this option. Alternatively, set `.Values.externalDatabase.existingSecret` to use a Secret you manage yourself (see [Secrets](#secrets)).

3. Loki (optional)

a) Loki chart dependency. Set `.Values.loki.setup` to `true`, for this option.

b) External Loki. Set `.Values.externalLoki.url` to the Loki HTTP URL, for this option.

4. Prometheus Metrics (optional)

a) Prometheus chart dependency. Set `.Values.prometheus.setup` to `true`, for this option.

b) External Prometheus. Set `.Values.externalPrometheus.url` to the Prometheus HTTP URL, for this option.

## Embeddings (disabled by default)

`install.embeddings.enabled` deploys the embeddings Kubernetes workload only. It is not the embeddings module-config `enabled` flag that starts generation or search workers.

Set `install.embeddings.enabled=true` only after `conduitplatform/embeddings` exists at `install.embeddings.image.tag` (defaults to `global.image.tag`). Chart `appVersion` does not mean that image exists.

Requires `global.secret.grpc_enable=true` (`GRPC_KEY`). The chart rejects `install.embeddings.enabled=true` when gRPC secrets are disabled.

Deploy the workload with module-config workers still disabled, then enable workers after the pod is running. `install.embeddings.enabled: false` removes the Deployment/Service; vector fields, indexes, embedding configs, and Redis queue state are retained.

## Redis HA (Sentinel)

`externalRedis.host`/`port`/`password` describe a single Redis server. For a Sentinel setup (for example the `redis-ha` chart) or Redis Cluster, set `externalRedis.config`: it is rendered as the `REDIS_CONFIG` environment variable of core (JSON, passed to ioredis; core hands the same configuration to the modules). The built-in Redis (`redis.enabled`) must be disabled and the `wait-for-redis` init container is not rendered, because there is no single service to wait for.

```yaml
redis:
  enabled: false
externalRedis:
  config:
    sentinels:
      - host: redis-ha-announce-0.redis.svc.cluster.local
        port: 26379
      - host: redis-ha-announce-1.redis.svc.cluster.local
        port: 26379
      - host: redis-ha-announce-2.redis.svc.cluster.local
        port: 26379
    name: mymaster
```

Keep passwords out of the values: put the whole JSON in a Secret and reference it (the Secret must exist in the release namespace; `existingConfigSecret` takes precedence over `config`):

```console
kubectl create secret generic conduit-redis-config \
  --from-literal=redis-config='{"sentinels":[{"host":"redis-ha-announce-0.redis.svc.cluster.local","port":26379}],"name":"mymaster","password":"<redis password>","sentinelPassword":"<sentinel password>"}'
```

```yaml
redis:
  enabled: false
externalRedis:
  existingConfigSecret: conduit-redis-config
  # existingConfigSecretKey: redis-config
```

Notes:

- When `REDIS_CONFIG` is set the application ignores `REDIS_HOST`, `REDIS_PORT`, `REDIS_PASSWORD`, `REDIS_USERNAME` and `REDIS_DB`, so the chart does not render them (`externalRedis.host`, `port`, `password` and `existingSecret` have no effect then). Put credentials and the database index inside the configuration (Redis Cluster: `{"nodes":[...],"options":{...}}`).
- `externalRedis.config` may also be a JSON string (it must be a JSON object; the chart fails the render otherwise). A map is preferred, a string over the default `{}` makes Helm print a harmless coalesce warning.
- A Sentinel failover drops connections for a few seconds: pub/sub messages published in that gap are lost and the last writes before the failover can be lost. Conduit repairs its state periodically (core reconciles its registry with Redis, modules re-register), but this is not a zero-loss setup.

## Service discovery, replicas and graceful termination

The chart's default probes query the gRPC health names `liveness` and `readiness`, so they require Conduit images (core, database, router and every module) that answer those names, i.e. a Conduit release that includes ConduitPlatform/Conduit#1715. `image.tag` / `appVersion` must point at such a release (the chart still carries `v0.16.17` there until it is bumped; with v0.16.17 images the `liveness`/`readiness` probes answer `SERVICE_UNKNOWN`, which fails a gRPC probe and restarts or never readies the pods, unless you set `global.healthNames.enabled=false`). The names, the headless Service change and the default startup probe name described below are controlled by ONE value, `global.healthNames.enabled` (default `true`). It can be set per component (`healthNames.enabled` on `core`, `database`, `router`, `module-settings` and `install.<module>`; precedence `install.<module>` > `module-settings` > `global.healthNames`; `core`, `database`, `router`: component > `global.healthNames`); `false` restores the legacy `""` probes and not-ready publishing for images that do not answer the names.

- Health names: `liveness` is SERVING whenever the process answers gRPC; `readiness` is SERVING once the module registered with core and can take RPCs (core: bootstrap and registry recovery finished), and NOT_SERVING before that and while shutting down. Readiness does not depend on the module being `active` or on its peers, because core calls an inactive module's `setConfig` RPC to reconfigure it. The empty name (functional state) is unchanged and is what core polls. What the switch changes: with `healthNames.enabled: true` (default) the readiness probe queries `readiness`, the liveness and the default startup probe query `liveness`, and `publishNotReadyAddresses` defaults to `false`; with `false` the readiness, liveness and default startup probes query `""` and the headless Services publish not-ready addresses. The router is the exception for its readiness probe: its `readiness` name turns SERVING when the router registers with core, before it has started HTTP and recovered its routes, so with the switch on (default) its readiness probe still queries `""` (SERVING once it can serve), its liveness and startup probes query `liveness`, and its headless Service keeps publishing not-ready addresses. An explicit `grpcService` (including `router.readinessProbe.grpcService`) of a probe (`global.probes.<probe>.grpcService`, or on a component / `module-settings` / `install.<module>`, `""` included) and an explicit `publishNotReadyAddresses` always win over the switch; `null` is the same as unset.
- Default startup probe: core, database, router and `install.*` modules get a gRPC `startupProbe` (service `""`, or `liveness` with the switch on; every 5s, 60 failures = 5 minutes) from `global.probes.startup`. It is used only when the component's own `startupProbe` is empty: a `startupProbe` that sets any field is rendered as given, exactly as before, and never gets a service from the defaults. Only a probe without any handler (just thresholds) gets the chart's grpc handler: it queries `""` as before, or `liveness` with the switch on; a probe's own `grpcService` always applies to it. Disable it with `global.probes.startup.enabled: false` (everywhere) or `startupProbe: {enabled: false}` (one component, or all modules through `module-settings`); `startupProbe: {enabled: true}` brings the default back for a component when it is disabled globally. Admin, redis and mongodb keep their opt-in startup probes. Redis and MongoDB probes are unchanged.
- Headless Services: modules, database, router and core resolve each other through `<component>-headless` Services. `publishNotReadyAddresses` is resolved per component in this order: (1) an explicit `service.publishNotReadyAddresses` of `core`, `database`, `router`, `module-settings` or `install.<module>`; (2) `true` whenever the component's readiness probe queries `""` (the legacy default, and always the router unless `router.readinessProbe.grpcService` says otherwise): an inactive module reports NOT_SERVING there and must stay reachable so core can call its `setConfig`; (3) an explicit `global.headlessService.publishNotReadyAddresses`; (4) `false`. So the global value cannot unpublish a component whose readiness probe queries `""`; set the component's own value for that. With the `readiness` name the default is `false`, because readiness then means "registered and able to take RPCs" and not-ready pods are only starting, shutting-down or crash-looping ones that gRPC clients must not resolve. Consequence: a component with the `readiness` name only becomes resolvable once its probe passes, so with `readinessProbe.enabled: false` pods are published as soon as they run.
- Registered address: modules (and database/router) register `<component>-headless:<containerPort>` as their `SERVICE_URL`, and modules reach core at `<core>-headless:<core containerPort>` (`CONDUIT_SERVER`). A headless Service resolves to pod IPs and bypasses Service port mapping, so the port is the one the container listens on (`containerPort`, `global.config.grpc_port` by default), not `service.tcp_port` / `service.grpc_port` of the ClusterIP Service. Defaults are unchanged (all 5000).
- Replicas and autoscaling: replicas of a module share one registered address (the headless Service name). Core tracks the module, not individual pods; a module is serving while at least one replica answers. gRPC clients round-robin across the Ready pods DNS returns. Modules close client connections after `GRPC_MAX_CONNECTION_AGE_MS` (default 300000, 5 minutes; `GRPC_MAX_CONNECTION_AGE_GRACE_MS` for the grace period), so clients re-resolve DNS and scale-out is picked up within that time; removed or not-Ready pods drop out of DNS. The same applies to `hpa.enabled`. Set `GRPC_MAX_CONNECTION_AGE_MS`, `GRPC_MAX_CONNECTION_AGE_GRACE_MS` (default 90000 ms), `SHUTDOWN_DRAIN_MS` and `SHUTDOWN_TIMEOUT_MS` in `module-settings.env` or `install.<module>.env` for modules, and in `database.env` and `router.env` for those components. Core does not recycle connections unless `GRPC_MAX_CONNECTION_AGE_MS` is set in `core.env`; set it (for example to 300000) when running several core replicas so modules spread over new ones. `SHUTDOWN_DRAIN_MS` and `SHUTDOWN_TIMEOUT_MS` apply to core as well. Core variables with code defaults belong in `core.env`: `SERVICE_MONITOR_*` (for example `SERVICE_MONITOR_INTERVAL_MS`, `SERVICE_MONITOR_FAILURE_THRESHOLD`), `SERVICE_RECHECK_MAX_MS`, `SERVICE_PRUNE_AFTER_MS`, `SERVICE_STATE_SYNC_INTERVAL_MS`.
- Graceful termination: modules handle SIGTERM by reporting not-ready, draining for about 5s (`SHUTDOWN_DRAIN_MS`), shutting the gRPC server down within `SHUTDOWN_TIMEOUT_MS` (15s) and exiting. `terminationGracePeriodSeconds` (default 30, `global.terminationGracePeriodSeconds`, `0` is honoured, overridable on `core`, `database`, `router`, `module-settings` and `install.<module>`) must stay above that total; raise it if you raise those variables. Admin, redis and mongodb keep the Kubernetes default.
- Router `preStop`: the router serves client HTTP/WebSocket traffic through its Service and Ingress, so by default it sleeps 5s (`router.preStop.sleepSeconds`) before SIGTERM so that endpoint removal propagates first. The default `type: exec` runs `sleep 5` and needs `sleep` in the image (the Conduit images are Alpine based, which ships it); the native `preStop.sleep` action (`type: sleep`) needs Kubernetes 1.30+ but no binary in the image. `router.preStop.enabled: false` (or `sleepSeconds: 0`) omits it.

The readiness, liveness and startup probes are native gRPC probes, which need Kubernetes 1.24+.

## Upgrading from 0.2.x to 0.3.0

- Every pod rolls: the pod templates of core, database, router and all modules change (startup probe, probe timeouts, `terminationGracePeriodSeconds`, registered addresses, and the router `preStop`).
- New defaults: a startup probe of 60 x 5s (5 minutes) for core, database, router and `install.*` modules; probe timeouts of 3s (readiness), 5s (liveness) and 5s (startup); `terminationGracePeriodSeconds: 30`; a router `preStop` sleep of 5s.
- `SERVICE_URL` and `CONDUIT_SERVER` now follow the container port (`containerPort`, `global.config.grpc_port` by default) instead of the ClusterIP Service port. Defaults are unchanged (all 5000); if you had set different Service and container ports, the registered addresses change.
- With `helm upgrade --reuse-values` Helm renders the new templates with the values stored in the release only, without the new chart defaults. Probes keep their old settings (timeouts stay at 1s) and no default startup probe is added, because `global.probes.startup` is not in the stored values; `terminationGracePeriodSeconds: 30` and the router `preStop` sleep still apply, since the templates fall back to them, and the health names switch resolves to enabled, because the template fallback is `true` (set `global.healthNames.enabled=false` explicitly if your images do not answer the names). Use `--reset-then-reuse-values` (Helm 3.14+), `--reset-values`, or set the values explicitly to get the startup probe and the new timeouts.
- The health names switch (`global.healthNames.enabled`) is on by default: the probes query `liveness`/`readiness` and the headless Services stop publishing not-ready addresses. This requires core and every module to run Conduit images that answer those names (a release that includes ConduitPlatform/Conduit#1715); set `global.healthNames.enabled=false` to keep the previous `""` probes and not-ready publishing.

## Pod scheduling

Every Conduit Deployment (`admin`, `core`, `database`, `mongodb`, `redis`, `router`, and `install.*` modules) honors `affinity`, `tolerations`, `nodeSelector`, and `priorityClassName`.

Set them under `global` to apply to all Deployments. A non-empty value on `admin`, `core`, `database`, `router`, `redis`, `mongodb`, `module-settings`, or `install.<module>` replaces the global value for that workload. `install.<module>` replaces `module-settings` when both are set.

Defaults are empty so existing installs are unchanged. Chart defaults do not pin architecture. To prefer ARM64 nodes (not require them):

```yaml
global:
  tolerations:
    - key: arch
      operator: Equal
      value: arm64
      effect: NoSchedule
  affinity:
    nodeAffinity:
      preferredDuringSchedulingIgnoredDuringExecution:
        - weight: 100
          preference:
            matchExpressions:
              - key: kubernetes.io/arch
                operator: In
                values:
                  - arm64
```

## Probes, strategy and priority

- `startupProbe`: available on `admin`, `core`, `database`, `router`, `redis`, `module-settings` and `install.<module>` (`install.<module>` is merged over `module-settings`; if the module defines a handler, the `module-settings` handler is dropped). `enabled: false` omits the probe (also lets an install module opt out of `module-settings.startupProbe`). It is rendered as given; when it has no handler the component's default one is added (gRPC on the container port, `httpGet /` on 8080 for admin, TCP on the redis port). For `admin`, `redis` and `mongodb` it is unset by default, so nothing is rendered, and `enabled: true` alone does not create a probe (at least one probe field must be set). For `core`, `database`, `router` and `install.*` modules an empty `startupProbe` falls back to the default gRPC probe of `global.probes.startup` (see [Service discovery, replicas and graceful termination](#service-discovery-replicas-and-graceful-termination)); a `startupProbe` that sets any field is never combined with those defaults.
- `readinessProbe.grpcService` / `livenessProbe.grpcService` / `startupProbe.grpcService`: the gRPC health service name queried by the probes of `core`, `database`, `router` and `install.*` modules. Unset (the default, also `null`) follows `healthNames.enabled` (`readiness` / `liveness` / `liveness`, or `""` when disabled); any string, `""` (omits the `service` field) included, wins. Precedence as for the other probe fields (`install.<module>` > `module-settings` > `global.probes`; `core`, `database`, `router`: component > `global.probes`). A `startupProbe.grpcService` only applies to the chart's own grpc handler (see the default startup probe above).
- `readinessProbe.enabled` / `livenessProbe.enabled`: set to `false` to omit that probe. For `admin`, `core`, `database` and `router`: component > `global.probes.readiness` / `global.probes.liveness` > enabled. For `install.<module>`: `install.<module>` > `module-settings` > `global.probes` > enabled.
- `strategy`: any Deployment `strategy` map on `admin`, `core`, `database`, `router`, `redis`, `module-settings` and `install.<module>` (a non-empty `install.<module>.strategy` replaces `module-settings.strategy`, no deep merge); nothing is rendered when empty (`redis.strategy` defaults to `type: Recreate`, which is required while Redis persistence uses a ReadWriteOnce volume). `mongodb.strategy` is also available and empty by default, which keeps the Kubernetes default.
- `priorityClassName`: on `global`, `module-settings` and every component. For `admin`, `core`, `database`, `router`, `redis` and `mongodb`: component > `global`. For `install.<module>`: `install.<module>` > `module-settings` > `global`. `module-settings` applies only to `install.*` modules.
- `redis.resources`, `mongodb.resources` and `core.waitForRedis.resources` set container resources for Redis, MongoDB and the wait-for-redis init container. `mongodb.startupProbe` works like the Redis one (default handler: TCP on the MongoDB port).
- `install.<module>.metrics` and `install.<module>.service` are optional for user-defined modules.

## Ingress TLS

`<component>.ingress.tls` (`router`, `core`, `admin`) renders `spec.tls` from the list as given. The scheme of the generated public URLs (`__DEFAULT_HOST_URL` of core and router, and `CONDUIT_API` for the admin UI, which follows `core.ingress`) is `https` when the corresponding `tls` is non-empty and `http` otherwise. Set `core.ingress.scheme` / `router.ingress.scheme` to `https` (or `http`) to override that, for example when TLS terminates in front of the Ingress (a load balancer, the ingress controller's default certificate, a service mesh) and no `spec.tls` block is wanted. `admin.ingress.tls` only affects the admin Ingress.

```yaml
router:
  ingress:
    enabled: true
    hostName: api.example.com
    scheme: https
```

## Label stability

`helm.sh/chart` and `app.kubernetes.io/version` are omitted from common resource labels so chart bumps do not rewrite `metadata.labels`. They are set as annotations on Deployment, Service, and ServiceMonitor object metadata. Pod templates use `conduit-helm.podLabels` (selector labels, component `app`, and values `podLabels`). Selectors are unchanged.

## Custom Resource Definition

By default this chart will install the Custom Resource Definition for Prometheus Service Monitors, located in crds/crd-servicemonitor.yaml.

The file is provided by: https://github.com/grafana/helm-charts/blob/main/charts/agent-operator/crds/monitoring.coreos.com_servicemonitors.yaml

This CRD is necessary if you want to use Prometheus and Service Monitors.

If you want to skip the deployment of this CRD, you may use the flag: `--skip-crds`

This CRD is also provided by default if you choose to deploy the Loki chart dependency.

## Secrets

Keys are created in `<fullname>-secret`. With the default `nameOverride: conduit` and a typical `helm install conduit`, that is still `conduit-secret`. On upgrade the chart looks up the scoped name, then legacy `conduit-secret`, so MASTER_KEY/GRPC_KEY are reused for any release name as long as `nameOverride` stays `conduit` (or `existingSecret` is set). Changing `nameOverride` or `fullnameOverride` changes the new Secret name — the one footgun; lookup still copies keys from `conduit-secret` if that Secret exists. `helm.sh/resource-policy: keep`.

The database module reads `DB_CONN_URI` and `DB_TYPE` from `conduit-database-secret`. Set `externalDatabase.existingSecret` to use your own Secret instead; the chart then does not render `conduit-database-secret`. Like `global.secret.existingSecret`, the Secret must already exist in the release namespace. It must contain `DB_CONN_URI` and `DB_TYPE` (`mongodb` or `postgres`); `DB_TYPE` may be omitted if `externalDatabase.type` is set, in which case it is passed to the database container as an environment variable (which takes precedence over the Secret). The database container imports every key of the Secret via `envFrom`. Set `mongodb.enabled: false` when using an external database. The decoded `DB_CONN_URI` value must be the plain connection URI (use `stringData`, or base64-encode it once under `data`), unlike `externalDatabase.url`, which is given base64-encoded. Do not point `externalDatabase.existingSecret` at the name `conduit-database-secret` while that Secret is still owned by the Helm release (a previous install without it): the upgrade would delete it.

## Values

## General
| Key | Type | Default | Description |
|-----|------|---------|-------------|
| nameOverride | string | `"conduit"` | Provide a name in place of `conduit` |
| fullnameOverride | string | `""` | String to fully override `"conduit-helm.fullname"` |
| kubeVersionOverride | string | `""` | Override the Kubernetes version, which is used to evaluate certain manifests |
| apiVersionOverrides | object | `{"ingress":""}` | Override for the Ingress API version |

## Global section
| Key | Type | Default | Description |
|-----|------|---------|-------------|
| global.affinity | object | `{}` | Pod affinity for all Deployments unless a component override is set |
| global.config.conduit_url | string | `""` | Override for "conduit-helm.conduit.url" |
| global.config.grpc_port | int | `5000` | GRPC port |
| global.config.metrics_port | int | `9100` | Metrics port, used for Prometheus |
| global.headlessService.publishNotReadyAddresses | bool | unset | Publish the addresses of pods that are not Ready in the headless Services of core, database, router and the `install.*` modules. Precedence per component: its own `service.publishNotReadyAddresses` (`install.<module>`, `module-settings`, `core`, `database`, `router`), then `true` whenever the component's readiness probe queries `""` (an inactive module reports NOT_SERVING there and must stay reachable so core can call its `setConfig`; this global value cannot unpublish such a component, the router included), then this value, then `false`. With the `readiness` name a pod is Ready once it registered and can take RPCs, independent of `active`; not-ready pods are only starting, shutting-down or crash-looping ones, which gRPC clients must not resolve |
| global.healthNames.enabled | bool | `true` | Use the `liveness`/`readiness` health names (readiness probe `readiness`, liveness and startup probes `liveness`, `publishNotReadyAddresses` `false`); the router's readiness probe still queries `""`, see the headless Services notes. Requires Conduit images that answer them (core and every module; a release that includes ConduitPlatform/Conduit#1715). `false` restores the `""` probes for images that do not. Overridable per component with `healthNames.enabled` |
| global.image.imagePullPolicy | string | `"Always"` | If defined, a imagePullPolicy applied to all Conduit deployments |
| global.image.repository | string | `"conduitplatform"` | Global repository option |
| global.image.tag | string | `"latest"` | Overrides the global Conduit image tag whose default is the chart appVersion |
| global.nodeSelector | object | `{}` | nodeSelector for all Deployments unless a component override is set |
| global.priorityClassName | string | `""` | Name of an existing PriorityClass for all Deployments unless a component override is set |
| global.probes.liveness.enabled | bool | `true` | Set to false to omit liveness probes everywhere (overridable per component with `livenessProbe.enabled`) |
| global.probes.liveness.grpcService | string | unset (follows `global.healthNames`) | gRPC health service queried by the liveness probe: `liveness` (SERVING whenever the process answers gRPC) when the health names are enabled (default), `""` (functional state) otherwise. Any string, `""` included, overrides it |
| global.probes.liveness.timeoutSeconds | int | `5` | Liveness probe timeout |
| global.probes.readiness.enabled | bool | `true` | Set to false to omit readiness probes everywhere (overridable per component with `readinessProbe.enabled`) |
| global.probes.readiness.grpcService | string | unset (follows `global.healthNames`) | gRPC health service queried by the readiness probe: `readiness` (SERVING once the module registered with core and can take RPCs; core: bootstrap and registry recovery finished) when the health names are enabled (default), `""` (functional state) otherwise. Any string, `""` included, overrides it |
| global.probes.readiness.timeoutSeconds | int | `3` | Readiness probe timeout |
| global.probes.startup.enabled | bool | `true` | Render the default startup probe of core, database, router and `install.*` modules when the component's own `startupProbe` is empty. `startupProbe.enabled: true` on a component re-enables it |
| global.probes.startup.failureThreshold | int | `60` | Startup probe failure threshold (60 x 5s = 5 minutes) |
| global.probes.startup.grpcService | string | unset (follows `global.healthNames`) | gRPC health service queried by the default startup probe: `liveness` when the health names are enabled (default), `""` otherwise. A component `startupProbe.grpcService` overrides it. It is added to the chart's own grpc handler only (the default probe, or a component probe without handler), never to a component probe that brings its own handler |
| global.probes.startup.periodSeconds | int | `5` | Startup probe period |
| global.probes.startup.timeoutSeconds | int | `5` | Startup probe timeout |
| global.secret.GRPC_KEY | string | `nil` | Optional GRPC Key override. Must be given in b64 format. |
| global.secret.MASTER_KEY | string | `nil` | Master Secret override. Must be given in b64 format. |
| global.secret.grpc_enable | bool | `true` | Optional GRPC Key option |
| global.terminationGracePeriodSeconds | int | `30` | Pod `terminationGracePeriodSeconds` of core, database, router and `install.*` modules (overridable per component with `terminationGracePeriodSeconds`). Must exceed the ~5s drain plus the 15s gRPC shutdown timeout of the app (plus the router `preStop` sleep) |
| global.tolerations | list | `[]` | Tolerations for all Deployments unless a component override is set |

## Install object
| Key | Type | Default | Description |
|-----|------|---------|-------------|
| install | object | See `values.yaml` | Choosing which microservices you want deployed (except for Admin-UI, Core, Database and Router). `install.embeddings` is disabled by default. |

## Module settings to apply to all services of the install object
| Key | Type | Default | Description |
|-----|------|---------|-------------|
| module-settings | object | | Default module settings for the microservices (except Admin-UI, Core, Database, Router) |
| module-settings.affinity | object | `{}` | Pod affinity for install.* modules (overrides global.affinity when set) |
| module-settings.annotations | object | `{}` | Extra annotations |
| module-settings.containerPort | int | `5000` | Configure for the container port |
| module-settings.env | list | `[]` | Extra environment variables |
| module-settings.envFrom | list | `[]` | Extra envFrom |
| module-settings.extraArgs | list | `[]` | Additional command line arguments |
| module-settings.extraContainers | list | `[]` | Additional containers to be added |
| module-settings.healthNames | object | unset (uses `global.healthNames`) | Use the `liveness`/`readiness` health names for install.* modules (`install.<module>.healthNames` > `module-settings` > `global.healthNames`). See `global.healthNames` |
| module-settings.initContainers | list | `[]` | Init containers |
| module-settings.livenessProbe | object | `{}` | Liveness probe overrides (initialDelaySeconds, periodSeconds, `grpcService`, ...). Set `enabled: false` to omit the probe. |
| module-settings.metrics.service.name | string | `"metrics"` | Metrics service name |
| module-settings.metrics.service.port | int | `9100` | Metrics service port |
| module-settings.metrics.service.targetPort | int | `9100` | Metrics service port |
| module-settings.metrics.serviceMonitor.additionalLabels | object | `{}` | Prometheus ServiceMonitor labels |
| module-settings.metrics.serviceMonitor.interval | string | `"30s"` | Prometheus ServiceMonitor interval |
| module-settings.metrics.serviceMonitor.metricRelabelings | list | `[]` | Prometheus [MetricRelabelConfigs] to apply to samples before ingestion |
| module-settings.metrics.serviceMonitor.name | string | `nil` | Optional name override |
| module-settings.metrics.serviceMonitor.namespace | string | `""` | Prometheus ServiceMonitor namespace |
| module-settings.metrics.serviceMonitor.relabelings | list | `[]` | Prometheus [RelabelConfigs] to apply to samples before scraping |
| module-settings.metrics.serviceMonitor.scheme | string | `""` | Prometheus ServiceMonitor scheme |
| module-settings.metrics.serviceMonitor.selector | object | `{}` | Prometheus ServiceMonitor selector |
| module-settings.metrics.serviceMonitor.tlsConfig | object | `{}` | Prometheus ServiceMonitor tlsConfig |
| module-settings.nodeSelector | object | `{}` | nodeSelector for install.* modules (overrides global.nodeSelector when set) |
| module-settings.podAnnotations | object | `{}` | Annotations |
| module-settings.podLabels | object | `{}` | Labels |
| module-settings.priorityClassName | string | `""` | Name of an existing PriorityClass for install.* modules (overrides global.priorityClassName when set) |
| module-settings.readinessProbe | object | `{}` | Readiness probe overrides (initialDelaySeconds, periodSeconds, `grpcService`, ...). Set `enabled: false` to omit the probe. |
| module-settings.replicas | int | `1` | Number of pods to run. Replicas of a module share one registered address (the headless Service name): core tracks the module, not individual pods, and gRPC clients round-robin across the Ready pods that DNS returns. A module is considered serving while at least one replica answers. Added replicas are picked up when clients recycle their connections (modules close them after `GRPC_MAX_CONNECTION_AGE_MS`, 5 minutes by default), removed or not-Ready ones drop out of DNS |
| module-settings.resources | object | `{"limits":{"cpu":"200m","memory":"500Mi"},"requests":{"cpu":"100m","memory":"300Mi"}}` | Resource limits and requests |
| module-settings.service | object | `{"annotations":{},"labels":{},"tcp_port":5000}` | Service configuration |
| module-settings.service.annotations | object | `{}` | Service annotations |
| module-settings.service.labels | object | `{}` | Service labels |
| module-settings.service.publishNotReadyAddresses | bool | unset (`true` while the readiness probe queries `""`, else `global.headlessService.publishNotReadyAddresses`, else `false`) | Publish not-Ready pod addresses in the headless Service of install.* modules (wins over everything else, see `global.headlessService.publishNotReadyAddresses`) |
| module-settings.service.tcp_port | int | `5000` | Service tcp port (ClusterIP Service). Modules register the headless Service name with the container port (`containerPort`), not this port |
| module-settings.startupProbe | object | `{}` | Startup probe for install.* modules (merged with `install.<module>.startupProbe`; a handler in the module probe replaces this one, `enabled: false` omits the probe), rendered as given when non-empty. If it defines no handler (grpc/httpGet/tcpSocket/exec) the default grpc handler is used. When empty, `global.probes.startup` applies |
| module-settings.strategy | object | `{}` | Deployment strategy for install.* modules, a non-empty `install.<module>.strategy` replaces it (no deep merge). Rendered when non-empty |
| module-settings.terminationGracePeriodSeconds | int | unset (uses `global.terminationGracePeriodSeconds`) | Pod terminationGracePeriodSeconds for install.* modules |
| module-settings.tolerations | list | `[]` | Tolerations for install.* modules (overrides global.tolerations when set) |
| module-settings.volumeMounts | list | `[]` | Additional volumeMounts |
| module-settings.volumes | list | `[]` | Additional volumes |

## Admin UI
| Key | Type | Default | Description |
|-----|------|---------|-------------|
| admin.affinity | object | `{}` | Pod affinity (overrides global.affinity when set) |
| admin.annotations | object | `{}` | Extra annotations |
| admin.enabled | bool | `true` | Optional module. |
| admin.env | list | `[]` | Extra environment variables to pass to the Admin Panel |
| admin.envFrom | list | `[]` | Extra envFrom to pass to the Admin Panel |
| admin.extraArgs | list | `[]` | Additional command line arguments to pass to the admin pod |
| admin.extraContainers | list | `[]` | Additional containers to be added to the admin pod |
| admin.image.imagePullPolicy | string | `""` (defaults to global.image.imagePullPolicy) | Image pull policy for the Admin Panel image |
| admin.image.name | string | `"conduit-ui"` | Image name |
| admin.image.repository | string | `""` | Intended images are from Dockerhub registry. Reminder: use tag latest for them. |
| admin.image.tag | string | `"latest"` | Tag to use for the Admin Panel image |
| admin.ingress | object | `{"annotations":null,"enabled":false,"extraPaths":[],"hostName":"","tls":[]}` | Enable an ingress resource for the Admin Panel |
| admin.ingress.annotations | string | `nil` | Additional ingress annotations |
| admin.ingress.extraPaths | list | `[]` | Additional ingress paths |
| admin.ingress.hostName | string | `""` | Hostnames must be provided if Ingress is enabled. |
| admin.ingress.ingressClassName | string | `""` | Defines which ingress controller will implement the resource |
| admin.ingress.tls | list | `[]` | Ingress TLS configuration (rendered as `spec.tls`). |
| admin.initContainers | list | `[]` | Init containers to add to the admin pod |
| admin.livenessProbe | object | `{}` | Liveness probe overrides (initialDelaySeconds, periodSeconds, ...). Set `enabled: false` to omit the probe. |
| admin.name | string | `"admin"` | Admin Panel name |
| admin.nodeSelector | object | `{}` | nodeSelector (overrides global.nodeSelector when set) |
| admin.podAnnotations | object | `{}` | Annotations to be added to admin pods |
| admin.podLabels | object | `{}` | Labels to be added to admin pods |
| admin.priorityClassName | string | `""` | Name of an existing PriorityClass for the pods (overrides `global.priorityClassName` when set; `module-settings` does not apply to this component) |
| admin.readinessProbe | object | `{}` | Readiness probe overrides (initialDelaySeconds, periodSeconds, ...). Set `enabled: false` to omit the probe. |
| admin.replicas | int | `1` | Number of Admin Panel pods to run |
| admin.resources | object | `{"limits":{"cpu":"200m","memory":"500Mi"},"requests":{"cpu":"100m","memory":"300Mi"}}` | Resource limits and requests for the Admin Panel |
| admin.service.annotations | object | `{}` | Admin service annotations |
| admin.service.http_port | int | `80` | Admin service http port |
| admin.service.labels | object | `{}` | Admin service labels |
| admin.service.loadBalancerIP | string | `""` | LoadBalancer will get created with the IP specified in this field |
| admin.service.nodePort | int | `31867` | Admin service http port for NodePort service type (only if `admin.service.type` is set to "NodePort") |
| admin.service.type | string | `"ClusterIP"` | Admin service type |
| admin.startupProbe | object | `{}` | Startup probe, rendered as given when non-empty. If it defines no handler (grpc/httpGet/tcpSocket/exec) the default httpGet handler is used. |
| admin.strategy | object | `{}` | Deployment strategy, rendered as given when non-empty, e.g. `{type: Recreate}` |
| admin.tolerations | list | `[]` | Tolerations (overrides global.tolerations when set) |
| admin.volumeMounts | list | `[]` | Additional volumeMounts to the Admin main container |
| admin.volumes | list | `[]` | Additional volumes to the Admin pod |

## Core
| Key | Type | Default | Description |
|-----|------|---------|-------------|
| core.affinity | object | `{}` | Pod affinity (overrides global.affinity when set) |
| core.annotations | object | `{}` | Extra annotations |
| core.containerPort | int | `5000` | Configure for the container port |
| core.env | list | `[]` | Extra environment variables to pass to the core |
| core.envFrom | list | `[]` | Extra envFrom to pass to the core |
| core.extraArgs | list | `[]` | Additional command line arguments to pass to the core pod |
| core.extraContainers | list | `[]` | Additional containers to be added to the core pod |
| core.healthNames | object | unset (uses `global.healthNames`) | Use the `liveness`/`readiness` health names for core. See `global.healthNames` |
| core.hostName | string | `""` | Alternative option for the host URL if ingress host is not defined. |
| core.image.imagePullPolicy | string | `""` (defaults to global.image.imagePullPolicy) | Image pull policy for the Core image |
| core.image.name | string | `"conduit"` | Image name |
| core.image.repository | string | `""` | Intended images are from Dockerhub registry. Reminder: use tag latest for them. |
| core.image.tag | string | `""` (defaults to global.image.tag) | Tag to use for the Core image |
| core.ingress | object | `{"annotations":null,"enabled":false,"extraPaths":[],"hostName":"","scheme":"","tls":[]}` | Enable an ingress resource for the Core |
| core.ingress.annotations | string | `nil` | Additional ingress annotations |
| core.ingress.extraPaths | list | `[]` | Additional ingress paths |
| core.ingress.hostName | string | `""` | Hostnames must be provided if Ingress is enabled. |
| core.ingress.ingressClassName | string | `""` | Defines which ingress controller will implement the resource |
| core.ingress.scheme | string | `""` | Scheme (`http` or `https`) of the public URLs generated from this ingress. Empty means `https` if `tls` is non-empty, otherwise `http`. Set `https` when TLS terminates in front of the Ingress (load balancer, the ingress controller's default certificate, a service mesh) and no `spec.tls` block is wanted. |
| core.ingress.tls | list | `[]` | Ingress TLS configuration (rendered as `spec.tls`). |
| core.initContainers | list | `[]` | Init containers to add to the core pod |
| core.livenessProbe | object | `{}` | Liveness probe overrides (initialDelaySeconds, periodSeconds, `grpcService`, ...). Set `enabled: false` to omit the probe. |
| core.metrics.enabled | bool | `true` | Deploy metrics service |
| core.metrics.service.name | string | `"metrics"` | Metrics service name |
| core.metrics.service.port | int | `9100` | Metrics service port |
| core.metrics.service.targetPort | int | `9100` | Metrics service port |
| core.metrics.serviceMonitor.additionalLabels | object | `{}` | Prometheus ServiceMonitor labels |
| core.metrics.serviceMonitor.interval | string | `"30s"` | Prometheus ServiceMonitor interval |
| core.metrics.serviceMonitor.metricRelabelings | list | `[]` | Prometheus [MetricRelabelConfigs] to apply to samples before ingestion |
| core.metrics.serviceMonitor.namespace | string | `""` | Prometheus ServiceMonitor namespace |
| core.metrics.serviceMonitor.relabelings | list | `[]` | Prometheus [RelabelConfigs] to apply to samples before scraping |
| core.metrics.serviceMonitor.scheme | string | `""` | Prometheus ServiceMonitor scheme |
| core.metrics.serviceMonitor.selector | object | `{}` | Prometheus ServiceMonitor selector |
| core.metrics.serviceMonitor.tlsConfig | object | `{}` | Prometheus ServiceMonitor tlsConfig |
| core.name | string | `"core"` | Core name |
| core.nodeSelector | object | `{}` | nodeSelector (overrides global.nodeSelector when set) |
| core.podAnnotations | object | `{}` | Annotations to be added to core pods |
| core.podLabels | object | `{}` | Labels to be added to core pods |
| core.priorityClassName | string | `""` | Name of an existing PriorityClass for the pods (overrides `global.priorityClassName` when set; `module-settings` does not apply to this component) |
| core.readinessProbe | object | `{}` | Readiness probe overrides (initialDelaySeconds, periodSeconds, ...). Set `enabled: false` to omit the probe. |
| core.replicas | int | `1` | Number of Core pods to run. Core replicas share the Redis-backed registry and state (periodic reconciliation); modules reach core through the headless Service and round-robin across the Ready core pods |
| core.resources | object | `{"limits":{"cpu":"200m","memory":"500Mi"},"requests":{"cpu":"100m","memory":"300Mi"}}` | Resource limits and requests for Core |
| core.service.annotations | object | `{}` | Core service annotations |
| core.service.grpc_port | int | `55152` | Core service grpc port (ClusterIP Service only; modules reach core through the headless Service on `core.containerPort`) |
| core.service.labels | object | `{}` | Core service labels |
| core.service.publishNotReadyAddresses | bool | unset (`true` while the readiness probe queries `""`, else `global.headlessService.publishNotReadyAddresses`, else `false`) | Publish not-Ready pod addresses in the core headless Service (wins over everything else, see `global.headlessService.publishNotReadyAddresses`) |
| core.service.loadBalancerIP | string | `""` | LoadBalancer will get created with the IP specified in this field |
| core.service.nodePort | int | `31868` | Core service http port for NodePort service type (only if `core.service.type` is set to "NodePort") |
| core.service.socket_port | int | `3001` | Core service socket port |
| core.service.tcp_port | int | `80` | Core service tcp port |
| core.service.type | string | `"ClusterIP"` | Core service type |
| core.startupProbe | object | `{}` | Startup probe, rendered as given when non-empty. If it defines no handler (grpc/httpGet/tcpSocket/exec) the default grpc handler is used. When empty, `global.probes.startup` applies; `enabled: false` omits the probe |
| core.strategy | object | `{}` | Deployment strategy, rendered as given when non-empty, e.g. `{type: Recreate}` |
| core.terminationGracePeriodSeconds | int | unset (uses `global.terminationGracePeriodSeconds`) | Pod terminationGracePeriodSeconds (overrides `global.terminationGracePeriodSeconds` when set) |
| core.tolerations | list | `[]` | Tolerations (overrides global.tolerations when set) |
| core.volumeMounts | list | `[]` | Additional volumeMounts to the core main container |
| core.volumes | list | `[]` | Additional volumes to the core pod |
| core.waitForRedis.image.pullPolicy | string | `"IfNotPresent"` | Image pull policy for the wait-for-redis init image |
| core.waitForRedis.image.repository | string | `"busybox"` | Repository for the wait-for-redis init image (must include `nc`) |
| core.waitForRedis.image.tag | string | `"1.36.1"` | Tag for the wait-for-redis init image |
| core.waitForRedis.resources | object | `{}` | Resource requests/limits for the wait-for-redis init container |

## Database
| Key | Type | Default | Description |
|-----|------|---------|-------------|
| database.affinity | object | `{}` | Pod affinity (overrides global.affinity when set) |
| database.annotations | object | `{}` | Extra annotations |
| database.containerPort | int | `5000` | Configure for the container port |
| database.env | list | `[]` | Extra environment variables to pass to the database |
| database.envFrom | list | `[]` | Extra envFrom to pass to the database |
| database.extraArgs | list | `[]` | Additional command line arguments to pass to the database pod |
| database.extraContainers | list | `[]` | Additional containers to be added to the database pod |
| database.healthNames | object | unset (uses `global.healthNames`) | Use the `liveness`/`readiness` health names for database. See `global.healthNames` |
| database.image.imagePullPolicy | string | `""` (defaults to global.image.imagePullPolicy) | Image pull policy for the Database image |
| database.image.name | string | `"database"` | Image name |
| database.image.repository | string | `""` | Intended images are from Dockerhub registry. Reminder: use tag latest for them. |
| database.image.tag | string | `""` (defaults to global.image.tag) | Tag to use for the Database image |
| database.initContainers | list | `[]` | Init containers to add to the database pod |
| database.livenessProbe | object | `{}` | Liveness probe overrides (initialDelaySeconds, periodSeconds, `grpcService`, ...). Set `enabled: false` to omit the probe. |
| database.metrics.enabled | bool | `true` | Deploy metrics service |
| database.metrics.service.name | string | `"metrics"` | Metrics service name |
| database.metrics.service.port | int | `9100` | Metrics service port |
| database.metrics.service.targetPort | int | `9100` | Metrics service port |
| database.metrics.serviceMonitor.additionalLabels | object | `{}` | Prometheus ServiceMonitor labels |
| database.metrics.serviceMonitor.interval | string | `"30s"` | Prometheus ServiceMonitor interval |
| database.metrics.serviceMonitor.metricRelabelings | list | `[]` | Prometheus [MetricRelabelConfigs] to apply to samples before ingestion |
| database.metrics.serviceMonitor.namespace | string | `""` | Prometheus ServiceMonitor namespace |
| database.metrics.serviceMonitor.relabelings | list | `[]` | Prometheus [RelabelConfigs] to apply to samples before scraping |
| database.metrics.serviceMonitor.scheme | string | `""` | Prometheus ServiceMonitor scheme |
| database.metrics.serviceMonitor.selector | object | `{}` | Prometheus ServiceMonitor selector |
| database.metrics.serviceMonitor.tlsConfig | object | `{}` | Prometheus ServiceMonitor tlsConfig |
| database.name | string | `"database-provider"` | Database name |
| database.nodeSelector | object | `{}` | nodeSelector (overrides global.nodeSelector when set) |
| database.podAnnotations | object | `{}` | Annotations to be added to database pods |
| database.podLabels | object | `{}` | Labels to be added to database pods |
| database.priorityClassName | string | `""` | Name of an existing PriorityClass for the pods (overrides `global.priorityClassName` when set; `module-settings` does not apply to this component) |
| database.readinessProbe | object | `{}` | Readiness probe overrides (initialDelaySeconds, periodSeconds, ...). Set `enabled: false` to omit the probe. |
| database.replicas | int | `1` | Number of Database pods to run. Replicas share one registered address (the headless Service name) and clients round-robin across the Ready pods; migrations and schema sync run idempotently under a distributed lock on every start |
| database.resources | object | `{"limits":{"cpu":"1000m","memory":"500Mi"},"requests":{"cpu":"100m","memory":"300Mi"}}` | Resource limits and requests for Database |
| database.service.annotations | object | `{}` | Database service annotations |
| database.service.labels | object | `{}` | Database service labels |
| database.service.publishNotReadyAddresses | bool | unset (`true` while the readiness probe queries `""`, else `global.headlessService.publishNotReadyAddresses`, else `false`) | Publish not-Ready pod addresses in the database headless Service (wins over everything else, see `global.headlessService.publishNotReadyAddresses`) |
| database.service.tcp_port | int | `5000` | Database service tcp port (ClusterIP Service). The module registers the headless Service name with `database.containerPort`, not this port |
| database.startupProbe | object | `{}` | Startup probe, rendered as given when non-empty. If it defines no handler (grpc/httpGet/tcpSocket/exec) the default grpc handler is used. When empty, `global.probes.startup` applies; `enabled: false` omits the probe |
| database.strategy | object | `{}` | Deployment strategy, rendered as given when non-empty, e.g. `{type: Recreate}` |
| database.terminationGracePeriodSeconds | int | unset (uses `global.terminationGracePeriodSeconds`) | Pod terminationGracePeriodSeconds (overrides `global.terminationGracePeriodSeconds` when set) |
| database.tolerations | list | `[]` | Tolerations (overrides global.tolerations when set) |
| database.volumeMounts | list | `[]` | Additional volumeMounts to the database main container |
| database.volumes | list | `[]` | Additional volumes to the database pod |

## Router
| Key | Type | Default | Description |
|-----|------|---------|-------------|
| router.affinity | object | `{}` | Pod affinity (overrides global.affinity when set) |
| router.annotations | object | `{}` | Extra annotations |
| router.containerPort | int | `5000` | Configure for the container port |
| router.enabled | bool | `true` | Optional module. |
| router.env | list | `[]` | Extra environment variables to pass to the router |
| router.envFrom | list | `[]` | Extra envFrom to pass to the router |
| router.extraArgs | list | `[]` | Additional command line arguments to pass to the router pod |
| router.extraContainers | list | `[]` | Additional containers to be added to the router pod |
| router.healthNames | object | unset (uses `global.healthNames`) | Use the `liveness`/`readiness` health names for router. See `global.healthNames`. The router's readiness probe still queries `""` (see `global.healthNames`) |
| router.hostName | string | `""` | Alternative option for the host URL if ingress host is not defined. |
| router.image.imagePullPolicy | string | `""` (defaults to global.image.imagePullPolicy) | Image pull policy for the Router image |
| router.image.name | string | `"router"` | Image name |
| router.image.repository | string | `""` | Intended images are from Dockerhub registry. Reminder: use tag latest for them. |
| router.image.tag | string | `""` (defaults to global.image.tag) | Tag to use for the Router image |
| router.ingress | object | `{"annotations":null,"enabled":false,"extraPaths":[],"hostName":"","scheme":"","tls":[]}` | Enable an ingress resource for the Router |
| router.ingress.annotations | string | `nil` | Additional ingress annotations |
| router.ingress.extraPaths | list | `[]` | Additional ingress paths |
| router.ingress.hostName | string | `""` | Hostnames must be provided if Ingress is enabled. |
| router.ingress.ingressClassName | string | `""` | Defines which ingress controller will implement the resource |
| router.ingress.scheme | string | `""` | Scheme (`http` or `https`) of the public URLs generated from this ingress. Empty means `https` if `tls` is non-empty, otherwise `http`. Set `https` when TLS terminates in front of the Ingress (load balancer, the ingress controller's default certificate, a service mesh) and no `spec.tls` block is wanted. |
| router.ingress.tls | list | `[]` | Ingress TLS configuration (rendered as `spec.tls`). |
| router.initContainers | list | `[]` | Init containers to add to the router pod |
| router.livenessProbe | object | `{}` | Liveness probe overrides (initialDelaySeconds, periodSeconds, `grpcService`, ...). Set `enabled: false` to omit the probe. |
| router.metrics.enabled | bool | `true` | Deploy metrics service |
| router.metrics.service.name | string | `"metrics"` | Metrics service name |
| router.metrics.service.port | int | `9100` | Metrics service port |
| router.metrics.service.targetPort | int | `9100` | Metrics service port |
| router.metrics.serviceMonitor.additionalLabels | object | `{}` | Prometheus ServiceMonitor labels |
| router.metrics.serviceMonitor.interval | string | `"30s"` | Prometheus ServiceMonitor interval |
| router.metrics.serviceMonitor.metricRelabelings | list | `[]` | Prometheus [MetricRelabelConfigs] to apply to samples before ingestion |
| router.metrics.serviceMonitor.namespace | string | `""` | Prometheus ServiceMonitor namespace |
| router.metrics.serviceMonitor.relabelings | list | `[]` | Prometheus [RelabelConfigs] to apply to samples before scraping |
| router.metrics.serviceMonitor.scheme | string | `""` | Prometheus ServiceMonitor scheme |
| router.metrics.serviceMonitor.selector | object | `{}` | Prometheus ServiceMonitor selector |
| router.metrics.serviceMonitor.tlsConfig | object | `{}` | Prometheus ServiceMonitor tlsConfig |
| router.name | string | `"router"` | Router name |
| router.nodeSelector | object | `{}` | nodeSelector (overrides global.nodeSelector when set) |
| router.podAnnotations | object | `{}` | Annotations to be added to router pods |
| router.podLabels | object | `{}` | Labels to be added to router pods |
| router.preStop.enabled | bool | `true` | Render the router `preStop` hook |
| router.preStop.sleepSeconds | int | `5` | Seconds to sleep in `preStop` before SIGTERM, so the router is removed from the Service/Ingress endpoints first. Keep it + 5s drain + 15s shutdown below `terminationGracePeriodSeconds`; 0 omits the hook |
| router.preStop.type | string | `"exec"` | `exec` runs `sleep <sleepSeconds>` in the container (needs `sleep` in the image); `sleep` uses the native `preStop.sleep` action (Kubernetes 1.30+, no binary needed in the image) |
| router.priorityClassName | string | `""` | Name of an existing PriorityClass for the pods (overrides `global.priorityClassName` when set; `module-settings` does not apply to this component) |
| router.readinessProbe | object | `{}` | Readiness probe overrides (initialDelaySeconds, periodSeconds, `grpcService`, ...). Set `enabled: false` to omit the probe. |
| router.replicas | int | `1` | Number of Router pods to run. Replicas share one registered address (the headless Service name) for core-to-router gRPC; client HTTP/WebSocket traffic is balanced by the Service/Ingress across the Ready pods |
| router.resources | object | `{"limits":{"cpu":"200m","memory":"500Mi"},"requests":{"cpu":"100m","memory":"300Mi"}}` | Resource limits and requests for Router |
| router.service.annotations | object | `{}` | Router service annotations |
| router.service.grpc_port | int | `5000` | Router service grpc port (ClusterIP Service only; the router registers the headless Service name with `router.containerPort`) |
| router.service.labels | object | `{}` | Router service labels |
| router.service.publishNotReadyAddresses | bool | unset (`true` while the readiness probe queries `""`, else `global.headlessService.publishNotReadyAddresses`, else `false`) | Publish not-Ready pod addresses in the router headless Service (wins over everything else, see `global.headlessService.publishNotReadyAddresses`) |
| router.service.loadBalancerIP | string | `""` | LoadBalancer will get created with the IP specified in this field |
| router.service.nodePort | int | `31869` | Router service http port for NodePort service type (only if `router.service.type` is set to "NodePort") |
| router.service.socket_port | int | `3001` | Router service socket port |
| router.service.tcp_port | int | `80` | Router service tcp port |
| router.service.type | string | `"ClusterIP"` | Router service type |
| router.startupProbe | object | `{}` | Startup probe, rendered as given when non-empty. If it defines no handler (grpc/httpGet/tcpSocket/exec) the default grpc handler is used. When empty, `global.probes.startup` applies; `enabled: false` omits the probe |
| router.strategy | object | `{}` | Deployment strategy, rendered as given when non-empty, e.g. `{type: Recreate}` |
| router.terminationGracePeriodSeconds | int | unset (uses `global.terminationGracePeriodSeconds`) | Pod terminationGracePeriodSeconds (overrides `global.terminationGracePeriodSeconds` when set) |
| router.tolerations | list | `[]` | Tolerations (overrides global.tolerations when set) |
| router.volumeMounts | list | `[]` | Additional volumeMounts to the router main container |
| router.volumes | list | `[]` | Additional volumes to the router pod |

## Redis
| Key | Type | Default | Description |
|-----|------|---------|-------------|
| redis.affinity | object | `{}` | Pod affinity (overrides global.affinity when set) |
| redis.annotations | object | `{}` | Extra annotations |
| redis.enabled | bool | `true` | Optional module. If set to false, you may specify an external redis URL in the following section. |
| redis.env | list | `[]` | Extra environment variables to pass to the redis |
| redis.envFrom | list | `[]` | Extra envFrom to pass to the redis |
| redis.extraArgs | list | `[]` | Additional command line arguments to pass to the redis pod |
| redis.extraContainers | list | `[]` | Additional containers to be added to the redis pod |
| redis.image.imagePullPolicy | string | IfNotPresent | Image pull policy for the redis image. |
| redis.image.tag | string | `"latest"` | Tag to use for the redis image |
| redis.initContainers | list | `[]` | Init containers to add to the redis pod |
| redis.name | string | `"redis"` | Redis name |
| redis.nodeSelector | object | `{}` | nodeSelector (overrides global.nodeSelector when set) |
| redis.podAnnotations | object | `{}` | Annotations to be added to redis pods |
| redis.podLabels | object | `{}` | Labels to be added to redis pods |
| redis.priorityClassName | string | `""` | Name of an existing PriorityClass for the pods (overrides global.priorityClassName when set) |
| redis.replicas | int | `1` | Number of Redis pods to run |
| redis.resources | object | `{}` | Redis container resource requests/limits |
| redis.service | object | `{"annotations":{},"labels":{}}` | Storage service configuration |
| redis.service.annotations | object | `{}` | Storage service annotations |
| redis.service.labels | object | `{}` | Storage service labels |
| redis.startupProbe | object | `{}` | Startup probe, rendered as given when non-empty. If it defines no handler (grpc/httpGet/tcpSocket/exec) a tcpSocket probe on the redis port is used. |
| redis.strategy | object | `{"type":"Recreate"}` | Deployment strategy, rendered as given when non-empty. `Recreate` (the default) is required while persistence uses a ReadWriteOnce volume, otherwise a rolling update can fail with a multi-attach error. |
| redis.tolerations | list | `[]` | Tolerations (overrides global.tolerations when set) |
| redis.volumeMounts | list | `[]` | Additional volumeMounts to the redis main container |
| redis.volumes | list | `[]` | Additional volumes to the redis pod |

## External Redis
| Key | Type | Default | Description |
|-----|------|---------|-------------|
| externalRedis.config | object or string | `{}` | Full Redis client configuration rendered as the `REDIS_CONFIG` environment variable of core (JSON passed to ioredis; core hands it to the modules): Sentinel `{"sentinels":[{"host":"...","port":26379}],"name":"mymaster"}`, or Redis Cluster `{"nodes":[...],"options":{...}}`. When set, `host`/`port`/`password` are ignored by the app, the wait-for-redis init container is not rendered and `redis.enabled` must be false. See [Redis HA (Sentinel)](#redis-ha-sentinel) |
| externalRedis.existingConfigSecret | string | `""` | Name of an existing Secret holding the `REDIS_CONFIG` JSON (key `existingConfigSecretKey`). Takes precedence over `config`; keeps Redis/Sentinel passwords out of the values |
| externalRedis.existingConfigSecretKey | string | `"redis-config"` | Key of `existingConfigSecret` that holds the JSON |
| externalRedis.host | string | `""` | External Redis server URL |
| externalRedis.password | string | `""` | External Redis password |
| externalRedis.port | int | `6379` | External Redis server port |
| externalRedis.secretAnnotations | object | `{}` | External Redis Secret annotations |
| externalRedis.existingSecret | string | `""` | The name of an existing secret with Redis credentials (must contain key `redis-password`). When it's set, the `externalRedis.password` parameter is ignored |

## MongoDB
| Key | Type | Default | Description |
|-----|------|---------|-------------|
| mongodb.affinity | object | `{}` | Pod affinity (overrides global.affinity when set) |
| mongodb.annotations | object | `{}` | Extra annotations |
| mongodb.enabled | bool | `true` | Optional module. If set to false, specify an external MongoDB or Postgres URL in the following section. |
| mongodb.env | list | `[]` | Extra environment variables to pass to the mongodb |
| mongodb.envFrom | list | `[]` | Extra envFrom to pass to the mongodb |
| mongodb.extraArgs | list | `[]` | Additional command line arguments to pass to the mongo pod |
| mongodb.extraContainers | list | `[]` | Additional containers to be added to the mongo pod |
| mongodb.image.imagePullPolicy | string | IfNotPresent | Image pull policy for the mongo image. |
| mongodb.image.tag | string | `"latest"` | Tag to use for the mongo image |
| mongodb.initContainers | list | `[]` | Init containers to add to the mongo pod |
| mongodb.name | string | `"mongodb"` | MongoDB name |
| mongodb.nodeSelector | object | `{}` | nodeSelector (overrides global.nodeSelector when set) |
| mongodb.podAnnotations | object | `{}` | Annotations to be added to mongo pods |
| mongodb.podLabels | object | `{}` | Labels to be added to mongo pods |
| mongodb.port | int | `27017` | Configure for the container port |
| mongodb.priorityClassName | string | `""` | Name of an existing PriorityClass for the pods (overrides global.priorityClassName when set) |
| mongodb.replicas | int | `1` | Number of Mongo pods to run |
| mongodb.resources | object | `{}` | MongoDB container resource requests/limits |
| mongodb.service | object | `{"annotations":{},"labels":{}}` | Mongo service configuration |
| mongodb.service.annotations | object | `{}` | Mongo service annotations |
| mongodb.service.labels | object | `{}` | Mongo service labels |
| mongodb.startupProbe | object | `{}` | Startup probe, rendered as given when non-empty. If it defines no handler (grpc/httpGet/tcpSocket/exec) a tcpSocket probe on the mongodb port is used. |
| mongodb.strategy | object | `{}` | Deployment strategy, rendered as given when non-empty (empty keeps the Kubernetes default). With persistence on a ReadWriteOnce volume, `{type: Recreate}` avoids multi-attach failures during rollouts. |
| mongodb.tolerations | list | `[]` | Tolerations (overrides global.tolerations when set) |
| mongodb.volumeMounts | list | `[]` | Additional volumeMounts to the mongodb main container |
| mongodb.volumes | list | `[]` | Additional volumes to the mongodb pod |

## External Database
| Key | Type | Default | Description |
|-----|------|---------|-------------|
| externalDatabase | object | `{"existingSecret":"","type":"","url":""}` | External Database section |
| externalDatabase.existingSecret | string | `""` | Use this Secret instead of the chart-managed `conduit-database-secret` (which is then not rendered). It must contain the key `DB_CONN_URI` and, unless `externalDatabase.type` is set, `DB_TYPE` (`mongodb` or `postgres`). The decoded `DB_CONN_URI` value must be the plain connection URI (use `stringData`, or base64-encode it once under `data`), unlike `externalDatabase.url`, which is given base64-encoded. When set, `externalDatabase.url` is ignored, and a non-empty `externalDatabase.type` is passed to the database container as the `DB_TYPE` environment variable (taking precedence over the Secret). The database container imports every key of this Secret via `envFrom`. Set `mongodb.enabled: false` when using an external database. Do not point this at the name `conduit-database-secret` while that Secret is still owned by the Helm release; the upgrade would delete it. |
| externalDatabase.type | string | `""` | Database type. Can be 'mongodb' or 'postgres'. |
| externalDatabase.url | string | `""` | URL for external Mongo or Postgres DB. Must be given in b64 format. |

## Loki
| Key | Type | Default | Description |
|-----|------|---------|-------------|
| loki.setup | bool | `true` | Install the Loki chart dependency (6.55 SingleBinary + filesystem) |
| loki.deploymentMode | string | `"SingleBinary"` | Loki deployment mode |
| loki.loki.auth_enabled | bool | `false` | Single tenant |
| loki.loki.commonConfig | object | `{"replication_factor":1}` | Minimum Loki common config |
| loki.loki.server | object | `{"http_listen_port":3100}` | Loki HTTP listen port |
| loki.loki.useTestSchema | bool | `true` | Filesystem test schema for SingleBinary |
| loki.lokiCanary.enabled | bool | `false` | Loki canary |
| loki.test.enabled | bool | `false` | Loki helm tests (require canary if enabled) |

## External Loki
| Key | Type | Default | Description |
|-----|------|---------|-------------|
| externalLoki | object | `{"url":""}` | External Loki section |

## Prometheus
| Key | Type | Default | Description |
|-----|------|---------|-------------|
| prometheus | object | `{"server":{"service":{"servicePort":9100}},"setup":true}` | Prometheus dependency configuration |
| prometheus.server | object | `{"service":{"servicePort":9100}}` | Override for Prometheus service port |

## External Prometheus
| Key | Type | Default | Description |
|-----|------|---------|-------------|
| externalPrometheus | object | `{"url":""}` | External Prometheus section |

----------------------------------------------
Autogenerated from chart metadata using [helm-docs v1.9.1](https://github.com/norwoodj/helm-docs/releases/v1.9.1)
