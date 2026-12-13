{{/*
-------------------- Names --------------------
*/}}

{{/*
Expand the name of the chart.
*/}}
{{- define "conduit-helm.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "conduit-helm.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "conduit-helm.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Join prefix-suffix and trunc to 63 chars.
Usage: include "conduit-helm.resourceName" (dict "prefix" $prefix "suffix" $suffix)
*/}}
{{- define "conduit-helm.resourceName" -}}
{{- printf "%s-%s" .prefix .suffix | trunc 63 | trimSuffix "-" -}}
{{- end }}

{{- define "conduit-helm.admin.fullname" -}}
{{- include "conduit-helm.resourceName" (dict "prefix" (include "conduit-helm.fullname" .) "suffix" .Values.admin.name) }}
{{- end }}

{{- define "conduit-helm.core.fullname" -}}
{{- include "conduit-helm.resourceName" (dict "prefix" (include "conduit-helm.fullname" .) "suffix" .Values.core.name) }}
{{- end }}

{{- define "conduit-helm.database.fullname" -}}
{{- include "conduit-helm.resourceName" (dict "prefix" (include "conduit-helm.fullname" .) "suffix" .Values.database.name) }}
{{- end }}

{{- define "conduit-helm.router.fullname" -}}
{{- include "conduit-helm.resourceName" (dict "prefix" (include "conduit-helm.fullname" .) "suffix" .Values.router.name) }}
{{- end }}

{{- define "conduit-helm.redis.fullname" -}}
{{- include "conduit-helm.resourceName" (dict "prefix" (include "conduit-helm.fullname" .) "suffix" .Values.redis.name) }}
{{- end }}

{{- define "conduit-helm.mongodb.fullname" -}}
{{- include "conduit-helm.resourceName" (dict "prefix" (include "conduit-helm.fullname" .) "suffix" .Values.mongodb.name) }}
{{- end }}

{{/*
-------------------- Configs --------------------
*/}}

{{/*
Create Conduit core default host.
*/}}
{{- define "conduit-helm.core.default_host" -}}
{{- if and .Values.core.ingress.enabled .Values.core.ingress.hostName -}}
{{- printf "%s://%s" (include "conduit-helm.ingress.scheme" .Values.core.ingress) .Values.core.ingress.hostName -}}
{{- else -}}
{{- printf "%s" .Values.core.hostName -}}
{{- end -}}
{{- end -}}

{{/*
Create Conduit router default host.
*/}}
{{- define "conduit-helm.router.default_host" -}}
{{- if and .Values.router.ingress.enabled .Values.router.ingress.hostName -}}
{{- printf "%s://%s" (include "conduit-helm.ingress.scheme" .Values.router.ingress) .Values.router.ingress.hostName -}}
{{- else -}}
{{- printf "%s" .Values.router.hostName -}}
{{- end -}}
{{- end -}}

{{/*
Create Conduit API URL which is used by the admin module.
*/}}
{{- define "conduit-helm.conduit.api" -}}
{{- if .Values.core.ingress.enabled -}}
{{- printf "%s://%s" (include "conduit-helm.ingress.scheme" .Values.core.ingress) .Values.core.ingress.hostName -}}
{{- end -}}
{{- end -}}

{{/*
Create Conduit URL which is used by the admin module.
*/}}
{{- define "conduit-helm.conduit.url" -}}
{{- if (not .Values.global.config.conduit_url) -}}
{{- printf "http://%s.%s.svc.cluster.local:%d" (include "conduit-helm.core.fullname" .) .Release.Namespace (int .Values.core.service.tcp_port) -}}
{{- else -}}
{{- printf "%s" .Values.global.config.conduit_url -}}
{{- end -}}
{{- end -}}

{{/*
Create connection URI for database.
*/}}
{{- define "conduit-helm.db.uri" -}}
{{- if .Values.mongodb.enabled -}}
{{- printf "mongodb://%s.%s.svc.cluster.local:%d" (include "conduit-helm.mongodb.fullname" .) .Release.Namespace (int .Values.mongodb.port) | b64enc -}}
{{- else -}}
{{- printf "%s" .Values.externalDatabase.url -}}
{{- end -}}
{{- end -}}

{{/*
Create database type variable.
*/}}
{{- define "conduit-helm.db.type" -}}
{{- if .Values.mongodb.enabled -}}
{{- printf "mongodb" -}}
{{- else -}}
{{- printf "%s" .Values.externalDatabase.type -}}
{{- end -}}
{{- end -}}

{{- define "conduit-helm.redis.passwordSecretName" -}}
{{- if .Values.externalRedis.existingSecret -}}
{{- .Values.externalRedis.existingSecret -}}
{{- else -}}
{{- include "conduit-helm.resourceName" (dict "prefix" (include "conduit-helm.fullname" .) "suffix" "redis") }}
{{- end -}}
{{- end }}

{{- define "conduit-helm.secretName" -}}
{{- if .Values.global.secret.existingSecret -}}
{{- .Values.global.secret.existingSecret -}}
{{- else -}}
{{- include "conduit-helm.resourceName" (dict "prefix" (include "conduit-helm.fullname" .) "suffix" "secret") }}
{{- end -}}
{{- end }}

{{/*
Name of the Secret holding DB_CONN_URI and DB_TYPE for the database module.
Uses externalDatabase.existingSecret when set, otherwise the chart-managed conduit-database-secret.
*/}}
{{- define "conduit-helm.databaseSecretName" -}}
{{- if .Values.externalDatabase.existingSecret -}}
{{- .Values.externalDatabase.existingSecret -}}
{{- else -}}
conduit-database-secret
{{- end -}}
{{- end }}

{{- define "conduit-helm.lookupSecretKey" -}}
{{- $name := include "conduit-helm.secretName" .root -}}
{{- $found := lookup "v1" "Secret" .root.Release.Namespace $name | default dict -}}
{{- $data := $found.data | default dict -}}
{{- if not (hasKey $data .key) -}}
{{- $found = lookup "v1" "Secret" .root.Release.Namespace "conduit-secret" | default dict -}}
{{- $data = $found.data | default dict -}}
{{- end -}}
{{- if hasKey $data .key -}}
{{- index $data .key -}}
{{- end -}}
{{- end }}

{{- define "conduit-helm.master_key" -}}
{{- if .Values.global.secret.MASTER_KEY -}}
{{- .Values.global.secret.MASTER_KEY -}}
{{- else -}}
{{- $existing := include "conduit-helm.lookupSecretKey" (dict "root" . "key" "MASTER_KEY") -}}
{{- if $existing -}}
{{- $existing -}}
{{- else -}}
{{- randAlphaNum 32 | b64enc -}}
{{- end -}}
{{- end -}}
{{- end }}

{{- define "conduit-helm.grpc_key" -}}
{{- if and .Values.global.secret.grpc_enable .Values.global.secret.GRPC_KEY -}}
{{- .Values.global.secret.GRPC_KEY -}}
{{- else if .Values.global.secret.grpc_enable -}}
{{- $existing := include "conduit-helm.lookupSecretKey" (dict "root" . "key" "GRPC_KEY") -}}
{{- if $existing -}}
{{- $existing -}}
{{- else -}}
{{- randAlphaNum 32 | b64enc -}}
{{- end -}}
{{- end -}}
{{- end }}

{{- define "conduit-helm.loki.serviceName" -}}
{{- if contains "loki" .Release.Name -}}
{{- .Release.Name -}}
{{- else -}}
{{- printf "%s-loki" .Release.Name -}}
{{- end -}}
{{- end }}

{{- define "conduit-helm.prometheus.serviceName" -}}
{{- if contains "prometheus" .Release.Name -}}
{{- printf "%s-server" .Release.Name -}}
{{- else -}}
{{- printf "%s-prometheus-server" .Release.Name -}}
{{- end -}}
{{- end }}

{{- define "conduit-helm.loki.url" -}}
{{- if .Values.loki.setup -}}
{{- $port := 3100 -}}
{{- if and .Values.loki.loki .Values.loki.loki.server .Values.loki.loki.server.http_listen_port -}}
{{- $port = .Values.loki.loki.server.http_listen_port -}}
{{- end -}}
{{- printf "http://%s.%s.svc.cluster.local:%d" (include "conduit-helm.loki.serviceName" .) .Release.Namespace (int $port) -}}
{{- else -}}
{{- .Values.externalLoki.url -}}
{{- end -}}
{{- end }}

{{- define "conduit-helm.prometheus.url" -}}
{{- if .Values.prometheus.setup -}}
{{- printf "http://%s.%s.svc.cluster.local:%d" (include "conduit-helm.prometheus.serviceName" .) .Release.Namespace (int .Values.prometheus.server.service.servicePort) -}}
{{- else -}}
{{- .Values.externalPrometheus.url -}}
{{- end -}}
{{- end }}

{{- define "conduit-helm.image" -}}
{{- if .digest -}}
{{- printf "%s@%s" .repository .digest -}}
{{- else -}}
{{- printf "%s:%s" .repository (default "latest" .tag) -}}
{{- end -}}
{{- end }}

{{- define "conduit-helm.appImage" -}}
{{- $repo := printf "%s/%s" (default .root.Values.global.image.repository .component.image.repository) .component.image.name -}}
{{- $tag := default .root.Chart.AppVersion (default .root.Values.global.image.tag .component.image.tag) -}}
{{- $digest := default .root.Values.global.image.digest .component.image.digest -}}
{{- include "conduit-helm.image" (dict "repository" $repo "tag" $tag "digest" $digest) -}}
{{- end }}

{{- define "conduit-helm.containerSecurityContext" -}}
{{- $ctx := .component.securityContext | default .root.Values.securityContext -}}
{{- if not (empty $ctx) }}
securityContext:
  {{- toYaml $ctx | nindent 2 }}
{{- end }}
{{- end }}

{{- define "conduit-helm.podSecurityContext" -}}
{{- $ctx := .component.podSecurityContext | default .root.Values.podSecurityContext -}}
{{- if not (empty $ctx) }}
securityContext:
  {{- toYaml $ctx | nindent 2 }}
{{- end }}
{{- end }}

{{- define "conduit-helm.boolOr" -}}
{{- if kindIs "bool" .override -}}
{{- .override -}}
{{- else -}}
{{- .fallback -}}
{{- end -}}
{{- end }}

{{/*
-------------------- Labels --------------------
*/}}

{{/*
Common labels. Omits helm.sh/chart and app.kubernetes.io/version so chart
bumps do not rewrite resource metadata labels.
*/}}
{{- define "conduit-helm.labels" -}}
{{ include "conduit-helm.selectorLabels" . }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Chart identity annotations for Deployment, Service, and ServiceMonitor
object metadata (not pod templates).
*/}}
{{- define "conduit-helm.chartAnnotations" -}}
helm.sh/chart: {{ include "conduit-helm.chart" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "conduit-helm.selectorLabels" -}}
app.kubernetes.io/name: {{ include "conduit-helm.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Pod template labels. Omits helm.sh/chart and app.kubernetes.io/version.
*/}}
{{- define "conduit-helm.podLabels" -}}
{{- $root := .root -}}
{{- $app := .app -}}
{{- $extra := default dict .extra -}}
{{ include "conduit-helm.selectorLabels" $root }}
{{- if $app }}
app: {{ $app }}
{{- end }}
{{- if not (empty $extra) }}
{{ toYaml $extra }}
{{- end }}
{{- end }}

{{/*
Validate global image tag version (must be 'latest', 'dev', 'next', or >= Chart.AppVersion)
*/}}
{{- define "conduit-helm.validateImageTag" -}}
{{- $tag := default "" .Values.global.image.tag -}}
{{- $min := .Chart.AppVersion -}}
{{- if and $tag (not (eq $tag "latest")) (not (eq $tag "dev")) (not (eq $tag "next")) (semverCompare (printf "<%s" $min) $tag) -}}
{{- fail (printf "global.image.tag '%s' is not supported by this chart; use 'latest', 'dev', 'next' or %s+" $tag $min) -}}
{{- end -}}
{{- end -}}

{{/*
Reject embeddings workload without GRPC_KEY
*/}}
{{- define "conduit-helm.validateEmbeddings" -}}
{{- $embeddings := default dict .Values.install.embeddings -}}
{{- if and $embeddings.enabled (not .Values.global.secret.grpc_enable) -}}
{{- fail "install.embeddings.enabled=true requires global.secret.grpc_enable=true so GRPC_KEY is mounted" -}}
{{- end -}}
{{- end -}}

{{/*
Return the ServiceAccount name
*/}}
{{- define "conduit-helm.serviceAccountName" -}}
{{- if .Values.serviceAccount.create -}}
{{- default (include "conduit-helm.fullname" .) .Values.serviceAccount.name -}}
{{- else -}}
{{- printf "%s" .Values.serviceAccount.name -}}
{{- end -}}
{{- end -}}

{{/*
-------------------- Versions --------------------
*/}}

{{/*
Return the appropriate apiVersion for ingress
*/}}
{{- define "conduit-helm.ingress.apiVersion" -}}
{{- if .Values.apiVersionOverrides.ingress -}}
{{- print .Values.apiVersionOverrides.ingress -}}
{{- else if semverCompare "<v1.19.x" (include "conduit-helm.kubeVersion" $) -}}
{{- print "networking.k8s.io/v1beta1" -}}
{{- else -}}
{{- print "networking.k8s.io/v1" -}}
{{- end -}}
{{- end -}}

{{/*
Return the target Kubernetes version
*/}}
{{- define "conduit-helm.kubeVersion" -}}
  {{- default .Capabilities.KubeVersion.Version .Values.kubeVersionOverride }}
{{- end -}}

{{/*
affinity / tolerations / nodeSelector / priorityClassName: component > module-settings > global
*/}}
{{- define "conduit-helm.podScheduling" -}}
{{- $root := .root -}}
{{- $component := default dict .component -}}
{{- $moduleSettings := default dict .moduleSettings -}}
{{- $global := default dict $root.Values.global -}}
{{- $affinity := $component.affinity | default $moduleSettings.affinity | default $global.affinity -}}
{{- $tolerations := $component.tolerations | default $moduleSettings.tolerations | default $global.tolerations -}}
{{- $nodeSelector := $component.nodeSelector | default $moduleSettings.nodeSelector | default $global.nodeSelector -}}
{{- $priorityClassName := $component.priorityClassName | default $moduleSettings.priorityClassName | default $global.priorityClassName -}}
{{- if not (empty $affinity) }}
affinity:
  {{- toYaml $affinity | nindent 2 }}
{{- end }}
{{- if not (empty $tolerations) }}
tolerations:
  {{- toYaml $tolerations | nindent 2 }}
{{- end }}
{{- if not (empty $nodeSelector) }}
nodeSelector:
  {{- toYaml $nodeSelector | nindent 2 }}
{{- end }}
{{- if $priorityClassName }}
priorityClassName: {{ $priorityClassName | quote }}
{{- end }}
{{- end -}}

{{/*
Whether a probe is rendered. Precedence: component > module-settings > global.probes.<kind> > true.
Only boolean `enabled` values are considered; renders the string "true" or "false".
Usage: include "conduit-helm.probeEnabled" (dict "overrides" (list $spec.readinessProbe $moduleSettings.readinessProbe $.Values.global.probes.readiness))
*/}}
{{- define "conduit-helm.probeEnabled" -}}
{{- $result := "true" -}}
{{- $found := false -}}
{{- range $o := .overrides -}}
{{- if and (not $found) (kindIs "map" $o) (kindIs "bool" $o.enabled) -}}
{{- $found = true -}}
{{- $result = ternary "true" "false" $o.enabled -}}
{{- end -}}
{{- end -}}
{{- $result -}}
{{- end -}}

{{/*
Whether the Conduit health names (`liveness`/`readiness`) are used: first boolean `enabled` found in the
`healthNames` maps given (component, module-settings, global.healthNames; null and absent are the same), else true (the
default: an empty or missing `healthNames` map means enabled; an explicit `false` at any level wins by precedence).
Renders "true" or "false".
Usage: include "conduit-helm.healthNamesEnabled" (dict "overrides" (list $spec.healthNames $moduleSettings.healthNames $.Values.global.healthNames))
*/}}
{{- define "conduit-helm.healthNamesEnabled" -}}
{{- include "conduit-helm.firstBool" (dict "key" "enabled" "overrides" .overrides "fallback" true) -}}
{{- end -}}

{{/*
gRPC health service queried by a probe (renders "" for the empty, functional-state name). `kind` is readiness, liveness
or startup. The first override map holding a string `grpcService` wins (the empty string is a valid value); null and
absent are the same. Without one the name follows the health names switch (`enabled`, "true"/"false"): off queries "",
on queries `readiness` (readiness probes) or `liveness` (liveness and startup probes). `functionalReadiness` (true) keeps
the readiness default on "" even with the switch on, for a component whose `readiness` name turns SERVING before it can
serve (the router).
Usage: include "conduit-helm.healthService" (dict "kind" "readiness" "enabled" "false" "overrides" (list $spec.readinessProbe $moduleSettings.readinessProbe $.Values.global.probes.readiness))
*/}}
{{- define "conduit-helm.healthService" -}}
{{- $service := "" -}}
{{- if and (eq .enabled "true") (not (and .functionalReadiness (eq .kind "readiness"))) -}}{{- $service = ternary "readiness" "liveness" (eq .kind "readiness") -}}{{- end -}}
{{- $found := false -}}
{{- range $o := .overrides -}}
{{- if and (not $found) (kindIs "map" $o) (kindIs "string" $o.grpcService) -}}
{{- $found = true -}}
{{- $service = $o.grpcService -}}
{{- end -}}
{{- end -}}
{{- $service -}}
{{- end -}}

{{/*
gRPC probe handler (`grpc:` block, to be piped through nindent); the `service` field is omitted for "" (see healthService).
Optional `functionalReadiness` is passed to healthService.
Usage: include "conduit-helm.grpcProbe" (dict "port" 5000 "kind" "readiness" "enabled" "false" "overrides" (list $spec.readinessProbe $moduleSettings.readinessProbe $.Values.global.probes.readiness))
*/}}
{{- define "conduit-helm.grpcProbe" -}}
{{- $service := include "conduit-helm.healthService" (dict "kind" .kind "enabled" .enabled "overrides" .overrides "functionalReadiness" .functionalReadiness) -}}
grpc:
  port: {{ .port }}
{{- if $service }}
  service: {{ $service | quote }}
{{- end }}
{{- end -}}

{{/*
Body of a startupProbe (empty when no probe is rendered). The probe is passed through as given (`enabled` and
`grpcService` are never rendered; `enabled: false` renders no probe); when it defines no handler (grpc, httpGet,
tcpSocket or exec) the component's default handler (the one its readiness/liveness probes use) is added.
Optional `defaults` (global.probes.startup): used instead when the given probe is empty, unless `defaults.enabled`
is false and the probe does not set `enabled: true`. A probe that sets any field is never combined with the
defaults, so existing user values render exactly as before.
`grpcService` becomes the `service` of the chart's own grpc handler only: the default probe body (probe's own
`grpcService`, else defaults', else the health names switch) or a user probe without handler (probe's own
`grpcService`; else, only when `enabled` is "true", defaults' or `liveness`; with the switch off it queries "" as before).
A user probe with its own handler is never given a service.
Usage:
  {{- with include "conduit-helm.startupProbe" (dict "probe" $probe "defaults" $.Values.global.probes.startup "enabled" "false" "handler" (dict "grpc" (dict "port" 5000))) }}
  startupProbe:
    {{- . | nindent 4 }}
  {{- end }}
*/}}
{{- define "conduit-helm.startupProbe" -}}
{{- $probe := deepCopy (default dict .probe) -}}
{{- $defaults := default dict .defaults -}}
{{- $own := deepCopy $probe -}}
{{- $disabled := and (kindIs "bool" $probe.enabled) (not $probe.enabled) -}}
{{- $forced := and (kindIs "bool" $probe.enabled) $probe.enabled -}}
{{- $service := "" -}}
{{- $_ := unset $probe "enabled" -}}
{{- $_ = unset $probe "grpcService" -}}
{{- if and (not $disabled) (empty $probe) (not (empty $defaults)) -}}
{{- if or $forced (not (kindIs "bool" $defaults.enabled)) $defaults.enabled -}}
{{- $probe = omit $defaults "enabled" "grpcService" -}}
{{- $service = include "conduit-helm.healthService" (dict "kind" "startup" "enabled" .enabled "overrides" (list $own $defaults)) -}}
{{- end -}}
{{- else if not $disabled -}}
{{- $overrides := ternary (list $own $defaults) (list $own) (eq .enabled "true") -}}
{{- $service = include "conduit-helm.healthService" (dict "kind" "startup" "enabled" .enabled "overrides" $overrides) -}}
{{- end -}}
{{- $hasHandler := false -}}
{{- range $k := list "grpc" "httpGet" "tcpSocket" "exec" -}}
{{- if hasKey $probe $k -}}{{- $hasHandler = true -}}{{- end -}}
{{- end -}}
{{- if and (not $disabled) (not (empty $probe)) -}}
{{- if not $hasHandler -}}
{{- $handler := deepCopy (default dict .handler) -}}
{{- if and $service (hasKey $handler "grpc") -}}{{- $_ = set (index $handler "grpc") "service" $service -}}{{- end -}}
{{- $probe = merge $probe $handler -}}
{{- end -}}
{{- toYaml $probe -}}
{{- end -}}
{{- end -}}

{{/*
Merge install.<module>.startupProbe over module-settings.startupProbe (renders YAML).
When the module probe defines a handler, the module-settings handler is dropped so the
result never holds two handlers; other fields are inherited.
*/}}
{{- define "conduit-helm.mergeStartupProbe" -}}
{{- $base := deepCopy (default dict .module) -}}
{{- $over := default dict .spec -}}
{{- $has := false -}}
{{- range $k := list "grpc" "httpGet" "tcpSocket" "exec" -}}
{{- if hasKey $over $k -}}{{- $has = true -}}{{- end -}}
{{- end -}}
{{- if $has -}}
{{- range $k := list "grpc" "httpGet" "tcpSocket" "exec" -}}{{- $_ := unset $base $k -}}{{- end -}}
{{- end -}}
{{- toYaml (mergeOverwrite $base (deepCopy $over)) -}}
{{- end -}}

{{/*
URL scheme of the public URLs generated from an Ingress (<component>.ingress.scheme).
Empty means https when `tls` is non-empty and http otherwise.
*/}}
{{- define "conduit-helm.ingress.scheme" -}}
{{- .scheme | default (ternary "https" "http" (not (empty .tls))) -}}
{{- end -}}


{{/*
First boolean `<key>` found in the override maps (in order), else the fallback; renders "true" or "false".
Usage: include "conduit-helm.firstBool" (dict "key" "publishNotReadyAddresses" "overrides" (list $spec.service $moduleSettings.service) "fallback" $.Values.global.headlessService.publishNotReadyAddresses)
*/}}
{{- define "conduit-helm.firstBool" -}}
{{- $result := ternary "true" "false" (eq (toString .fallback) "true") -}}
{{- $found := false -}}
{{- $key := .key -}}
{{- range $o := .overrides -}}
{{- if and (not $found) (kindIs "map" $o) (kindIs "bool" (index $o $key)) -}}
{{- $found = true -}}
{{- $result = ternary "true" "false" (index $o $key) -}}
{{- end -}}
{{- end -}}
{{- $result -}}
{{- end -}}

{{/*
Value of `publishNotReadyAddresses` of a headless Service. Precedence: an explicit boolean in `service` (component,
module-settings); `true` when the component's effective readiness health service is "" (the functional state: an
inactive module reports NOT_SERVING there and must stay reachable so core can call its setConfig; a global value cannot
unpublish it); an explicit global.headlessService.publishNotReadyAddresses (null and absent are the same); else
`false` (the readiness health service is `readiness`: a pod is Ready once it registered and can take RPCs, even when
the module is inactive). Optional `functionalReadiness` as for healthService. Renders "true" or "false".
Usage: include "conduit-helm.publishNotReadyAddresses" (dict "root" $ "service" (list $spec.service $moduleSettings.service) "readiness" (list $spec.readinessProbe $moduleSettings.readinessProbe $.Values.global.probes.readiness) "health" (list $spec.healthNames $moduleSettings.healthNames $.Values.global.healthNames))
*/}}
{{- define "conduit-helm.publishNotReadyAddresses" -}}
{{- $global := default dict .root.Values.global -}}
{{- $headless := default dict $global.headlessService -}}
{{- $result := "" -}}
{{- range $o := .service -}}
{{- if and (not $result) (kindIs "map" $o) (kindIs "bool" $o.publishNotReadyAddresses) -}}{{- $result = ternary "true" "false" $o.publishNotReadyAddresses -}}{{- end -}}
{{- end -}}
{{- if not $result -}}
{{- $enabled := include "conduit-helm.healthNamesEnabled" (dict "overrides" .health) -}}
{{- $readiness := include "conduit-helm.healthService" (dict "kind" "readiness" "enabled" $enabled "overrides" .readiness "functionalReadiness" .functionalReadiness) -}}
{{- if eq $readiness "" -}}
{{- $result = "true" -}}
{{- else -}}
{{- $result = include "conduit-helm.firstBool" (dict "key" "publishNotReadyAddresses" "overrides" (list $headless) "fallback" false) -}}
{{- end -}}
{{- end -}}
{{- $result -}}
{{- end -}}

{{/*
terminationGracePeriodSeconds: first value set (not null; 0 is honoured) in component, module-settings,
global.terminationGracePeriodSeconds, else 30.
Usage: include "conduit-helm.terminationGracePeriodSeconds" (dict "root" $ "component" $spec "moduleSettings" $moduleSettings)
*/}}
{{- define "conduit-helm.terminationGracePeriodSeconds" -}}
{{- $result := 30 -}}
{{- $found := false -}}
{{- range $o := list (default dict .component) (default dict .moduleSettings) (default dict .root.Values.global) -}}
{{- if and (not $found) (kindIs "map" $o) (not (kindIs "invalid" (index $o "terminationGracePeriodSeconds"))) -}}
{{- $found = true -}}
{{- $result = int (index $o "terminationGracePeriodSeconds") -}}
{{- end -}}
{{- end -}}
{{- $result -}}
{{- end -}}

{{/*
-------------------- External Redis --------------------
*/}}

{{/*
JSON of externalRedis.config (a map is serialised, a string must already be a JSON object). Empty when unset.
*/}}
{{- define "conduit-helm.externalRedis.configJson" -}}
{{- $c := .Values.externalRedis.config -}}
{{- if kindIs "string" $c -}}
{{- if $c -}}
{{- $parsed := fromJson $c -}}
{{- /* fromJson returns {"Error": "<message>"} instead of failing (Helm 3.8), and null for the JSON value null. A real object with an "Error" key is only a failure when it is that single key holding a JSON decoder message. */ -}}
{{- if or (eq (toJson $parsed) "null") (and (eq (len $parsed) 1) (hasKey $parsed "Error") (kindIs "string" (get $parsed "Error")) (regexMatch "^(invalid character|unexpected end of JSON input|unexpected |json: cannot unmarshal)" (get $parsed "Error"))) -}}
{{- fail (printf "externalRedis.config is not a valid JSON object: %s" (ternary "null is not an object" (get $parsed "Error") (eq (toJson $parsed) "null"))) -}}
{{- end -}}
{{- $c | trim -}}
{{- end -}}
{{- else if $c -}}
{{- toJson $c -}}
{{- end -}}
{{- end -}}

{{/*
"true" when Redis is configured through externalRedis.config or externalRedis.existingConfigSecret (REDIS_CONFIG).
*/}}
{{- define "conduit-helm.externalRedis.configured" -}}
{{- if or .Values.externalRedis.existingConfigSecret (include "conduit-helm.externalRedis.configJson" .) -}}
{{- if .Values.redis.enabled -}}
{{- fail "externalRedis.config / externalRedis.existingConfigSecret require redis.enabled=false" -}}
{{- end -}}
true
{{- end -}}
{{- end -}}
