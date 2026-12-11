---
title: Upgrade Apache APISIX
sidebar_label: Upgrade
sidebar_position: 2
---

# Upgrade Apache APISIX from 3.18.0 to 3.21.0

OBaaS upgrades the Apache APISIX image from `3.18.0-ubuntu` to
`3.21.0-ubuntu` and the APISIX Helm chart from 2.17.0 to 3.1.0. Upgrade
APISIX through the OBaaS chart. Do not upgrade the APISIX image or subchart
independently because OBaaS supplies its service discovery, observability, and
Admin API configuration.

:::warning

This upgrade contains breaking changes. Back up the APISIX etcd database and
audit the APISIX runtime configuration before upgrading. Do not use Helm's
`--reuse-values` option; pass the prepared values files explicitly.

:::

Review the complete upstream release notes for
[APISIX 3.19.0](https://apisix.apache.org/blog/2026/09/28/release-apache-apisix-3.19.0/),
[APISIX 3.20.0](https://apisix.apache.org/blog/2026/11/11/release-apache-apisix-3.20.0/),
and [APISIX 3.21.0](https://apisix.apache.org/blog/2026/11/20/release-apache-apisix-3.21.0/).

## Breaking changes to review

<table aria-label="APISIX 3.21.0 upgrade considerations">
  <thead>
    <tr>
      <th scope="col">Area</th>
      <th scope="col">Change and required action</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <th scope="row">Admin API credentials</th>
      <td>APISIX chart 3.x rejects the public default keys from older chart versions. OBaaS creates non-public admin and viewer keys in the <code>apisix-admin-credentials</code> Secret and retains them on later upgrades. Update every external Admin API client to use the new key.</td>
    </tr>
    <tr>
      <th scope="row">Authentication and authorization</th>
      <td>Review configurations that use <code>basic-auth</code>, <code>authz-keycloak</code>, <code>openid-connect</code>, <code>wolf-rbac</code>, <code>forward-auth</code>, or <code>jwe-decrypt</code>. These plugins have stricter credential, permission, issuer, or forwarded-header behavior.</td>
    </tr>
    <tr>
      <th scope="row">Batch requests</th>
      <td>The <code>batch-requests</code> plugin limits one subresponse to 1 MiB and all subresponses to 10 MiB. Configure explicit plugin metadata limits if clients require larger responses.</td>
    </tr>
    <tr>
      <th scope="row">Workflow plugin</th>
      <td>The <code>workflow</code> plugin rejects malformed expressions and rules containing more than one action. Validate every existing workflow configuration.</td>
    </tr>
    <tr>
      <th scope="row">TLS upstreams</th>
      <td>HTTPS and gRPCS upstreams with <code>tls.verify: true</code> now validate the certificate chain and hostname. Verify trust anchors, certificate subject alternative names, and <code>upstream_host</code> settings.</td>
    </tr>
    <tr>
      <th scope="row">Metrics</th>
      <td>Stream Prometheus metrics include new <code>service</code> and <code>service_id</code> labels. Review queries, alerts, dashboards, and remote-write consumers that expect an exact label set.</td>
    </tr>
    <tr>
      <th scope="row">Encrypted plugin fields</th>
      <td>Values written by APISIX 3.21.0 cannot be read by APISIX 3.18.0. Back up etcd and avoid Admin API writes while old and new pods overlap. A rollback after an encrypted value is written requires restoring the pre-upgrade etcd backup.</td>
    </tr>
    <tr>
      <th scope="row">etcd access</th>
      <td>APISIX chart 3.x restricts bundled etcd access with a NetworkPolicy. OBaaS labels the new APISIX pods automatically, but old APISIX pods can temporarily lose etcd access during the rollout. Audit and explicitly allow any additional pods that connect directly to APISIX etcd.</td>
    </tr>
    <tr>
      <th scope="row">HTTP parsing</th>
      <td>APISIX 3.21.0 rejects malformed headers and excessive chunked-request framing more strictly. Test representative clients and upstream services.</td>
    </tr>
  </tbody>
</table>

## Prepare for the upgrade

Record the current release and image:

```shell
helm status <app-release> -n <application-namespace>

kubectl -n <application-namespace> get deployment \
  <app-release>-apisix \
  -o jsonpath='{.spec.template.spec.containers[?(@.name=="apisix")].image}{"\n"}'
```

Back up the APISIX etcd database with your standard etcd backup procedure.
Retain the backup until upgrade and rollback validation are complete.

Audit the resources stored in APISIX etcd, including Routes, Services,
Consumers, Upstreams, Plugin Configs, Global Rules, and plugin metadata. These
runtime resources might not be present in the OBaaS Helm values files. Pay
particular attention to the plugins and behaviors in the preceding table.

By default, the OBaaS chart creates the `apisix-admin-credentials` Secret. To
manage it with External Secrets or another GitOps workflow, create a Secret of
that name with non-empty `admin` and `viewer` keys before upgrading and add this
override:

```yaml
apisixAdminCredentials:
  create: false
```

## Run the upgrade

Use this checkout's OBaaS chart and pass the prepared values files explicitly:

```shell
helm upgrade <app-release> helm/infra-charts/obaas \
  --namespace <application-namespace> \
  -f <base-values-file> \
  -f <environment-overrides-file> \
  --wait \
  --timeout 15m
```

Wait for the APISIX rollout:

```shell
kubectl -n <application-namespace> rollout status \
  deployment/<app-release>-apisix \
  --timeout=10m
```

## Verify the upgrade

Confirm that every APISIX pod is ready and uses the expected image:

```shell
kubectl -n <application-namespace> get pods \
  -l app.kubernetes.io/name=apisix

kubectl -n <application-namespace> get deployment \
  <app-release>-apisix \
  -o jsonpath='{.spec.template.spec.containers[?(@.name=="apisix")].image}{"\n"}'
```

The expected image is `docker.io/apache/apisix:3.21.0-ubuntu`.

Open a tunnel to the Admin API:

```shell
kubectl -n <application-namespace> port-forward \
  service/<app-release>-apisix-admin 9180:9180
```

In another terminal, retrieve the new admin key and verify Admin API access and
the OpenTelemetry plugin metadata:

```shell
admin_key="$(kubectl -n <application-namespace> get secret \
  apisix-admin-credentials \
  -o jsonpath='{.data.admin}' | base64 --decode)"

curl --fail-with-body \
  -H "X-API-KEY: ${admin_key}" \
  http://127.0.0.1:9180/apisix/admin/routes

curl --fail-with-body \
  -H "X-API-KEY: ${admin_key}" \
  http://127.0.0.1:9180/apisix/admin/plugin_metadata/opentelemetry
```

Also verify Eureka service discovery, representative routes, authentication
and authorization, custom plugins, APISIX metrics, and APISIX traces and
correlated logs in SigNoz. Check the APISIX, metadata sidecar, and etcd logs for
repeated errors.

## Roll back

If APISIX field encryption is enabled and APISIX 3.21.0 has written encrypted
configuration, restore the pre-upgrade etcd backup before starting APISIX
3.18.0. A normal Helm rollback does not convert the encrypted data.

If no incompatible encrypted data was written, use the normal Helm rollback:

```shell
helm history <app-release> -n <application-namespace>

helm rollback <app-release> <revision> \
  --namespace <application-namespace> \
  --wait \
  --timeout 15m
```

Repeat the route, discovery, authentication, observability, and custom-plugin
checks after rollback.
