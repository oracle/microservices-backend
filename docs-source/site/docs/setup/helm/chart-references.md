---
title: Dependent Helm Chart References
sidebar_position: 4
---

Use this page to find the README and complete values reference for each Helm
chart used by OBaaS. The versions in the tables are **dependency chart
versions**, not necessarily the versions of the applications or container
images that those charts deploy.

For the OBaaS product version, the top-level `obaas` and `obaas-prereqs` chart
versions, deployed application versions, image versions, and changes in this
release, see the [release notes](../../rel_notes/index.mdx). For clarity, OBaaS
27.1.0 currently uses chart version 0.2.0 for both top-level charts. The chart
version and product version use separate version sequences.

## `obaas` Dependencies

These dependencies are declared by `helm/infra-charts/obaas/Chart.yaml`.

<table aria-label="obaas dependent Helm chart references">
  <thead>
    <tr>
      <th scope="col">Dependency chart</th>
      <th scope="col">Chart version</th>
      <th scope="col">Chart README</th>
      <th scope="col">Values reference</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <th scope="row"><code>ai-optimizer</code></th>
      <td>2.0.3</td>
      <td><a href="https://github.com/oracle/ai-optimizer/blob/v2.0.3/helm/README.md" target="_blank" rel="noopener noreferrer">README</a></td>
      <td><a href="https://github.com/oracle/ai-optimizer/blob/v2.0.3/helm/values.yaml" target="_blank" rel="noopener noreferrer">values.yaml</a></td>
    </tr>
    <tr>
      <th scope="row"><code>apisix</code></th>
      <td>3.1.0</td>
      <td><a href="https://github.com/apache/apisix-helm-chart/blob/apisix-3.1.0/charts/apisix/README.md" target="_blank" rel="noopener noreferrer">README</a></td>
      <td><a href="https://github.com/apache/apisix-helm-chart/blob/apisix-3.1.0/charts/apisix/values.yaml" target="_blank" rel="noopener noreferrer">values.yaml</a></td>
    </tr>
    <tr>
      <th scope="row"><code>gateway-helm</code></th>
      <td>1.9.1</td>
      <td>Local customized chart</td>
      <td>Local customized chart</td>
    </tr>
    <tr>
      <th scope="row"><code>k8s-infra</code></th>
      <td>0.15.0</td>
      <td><a href="https://github.com/SigNoz/charts/blob/k8s-infra-0.15.0/charts/k8s-infra/README.md" target="_blank" rel="noopener noreferrer">README</a></td>
      <td><a href="https://github.com/SigNoz/charts/blob/k8s-infra-0.15.0/charts/k8s-infra/values.yaml" target="_blank" rel="noopener noreferrer">values.yaml</a></td>
    </tr>
    <tr>
      <th scope="row"><code>signoz</code></th>
      <td>1.0.1</td>
      <td><a href="https://github.com/SigNoz/charts/blob/signoz-1.0.1/charts/signoz/README.md" target="_blank" rel="noopener noreferrer">README</a></td>
      <td><a href="https://github.com/SigNoz/charts/blob/signoz-1.0.1/charts/signoz/values.yaml" target="_blank" rel="noopener noreferrer">values.yaml</a></td>
    </tr>
    <tr>
      <th scope="row"><code>signoz-dashboards</code></th>
      <td>0.1.6</td>
      <td>Local OBaaS chart</td>
      <td>Local OBaaS chart</td>
    </tr>
  </tbody>
</table>

## `obaas-prereqs` Dependencies

These cluster-singleton dependencies are declared by
`helm/infra-charts/obaas-prereqs/Chart.yaml`.

<table aria-label="obaas-prereqs dependent Helm chart references">
  <thead>
    <tr>
      <th scope="col">Dependency chart</th>
      <th scope="col">Chart version</th>
      <th scope="col">Chart README</th>
      <th scope="col">Values reference</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <th scope="row"><code>coherence-operator</code></th>
      <td>3.6.0</td>
      <td><a href="https://github.com/oracle/coherence-operator/blob/v3.6.0/helm-charts/coherence-operator/README.md" target="_blank" rel="noopener noreferrer">README</a></td>
      <td><a href="https://github.com/oracle/coherence-operator/blob/v3.6.0/helm-charts/coherence-operator/values.yaml" target="_blank" rel="noopener noreferrer">values.yaml</a></td>
    </tr>
    <tr>
      <th scope="row"><code>external-secrets</code></th>
      <td>2.10.0</td>
      <td><a href="https://github.com/external-secrets/external-secrets/blob/helm-chart-2.10.0/deploy/charts/external-secrets/README.md" target="_blank" rel="noopener noreferrer">README</a></td>
      <td><a href="https://github.com/external-secrets/external-secrets/blob/helm-chart-2.10.0/deploy/charts/external-secrets/values.yaml" target="_blank" rel="noopener noreferrer">values.yaml</a></td>
    </tr>
    <tr>
      <th scope="row"><code>kube-state-metrics</code></th>
      <td>8.4.2</td>
      <td><a href="https://github.com/prometheus-community/helm-charts/blob/kube-state-metrics-8.4.2/charts/kube-state-metrics/README.md" target="_blank" rel="noopener noreferrer">README</a></td>
      <td><a href="https://github.com/prometheus-community/helm-charts/blob/kube-state-metrics-8.4.2/charts/kube-state-metrics/values.yaml" target="_blank" rel="noopener noreferrer">values.yaml</a></td>
    </tr>
    <tr>
      <th scope="row"><code>metrics-server</code></th>
      <td>3.14.0</td>
      <td><a href="https://github.com/kubernetes-sigs/metrics-server/blob/metrics-server-helm-chart-3.14.0/charts/metrics-server/README.md" target="_blank" rel="noopener noreferrer">README</a></td>
      <td><a href="https://github.com/kubernetes-sigs/metrics-server/blob/metrics-server-helm-chart-3.14.0/charts/metrics-server/values.yaml" target="_blank" rel="noopener noreferrer">values.yaml</a></td>
    </tr>
    <tr>
      <th scope="row"><code>opentelemetry-operator</code></th>
      <td>0.122.0</td>
      <td><a href="https://github.com/open-telemetry/opentelemetry-helm-charts/blob/opentelemetry-operator-0.122.0/charts/opentelemetry-operator/README.md" target="_blank" rel="noopener noreferrer">README</a></td>
      <td><a href="https://github.com/open-telemetry/opentelemetry-helm-charts/blob/opentelemetry-operator-0.122.0/charts/opentelemetry-operator/values.yaml" target="_blank" rel="noopener noreferrer">values.yaml</a></td>
    </tr>
    <tr>
      <th scope="row"><code>oracle-database-operator</code></th>
      <td>0.2.0</td>
      <td>Local vendored chart</td>
      <td>Local vendored chart</td>
    </tr>
    <tr>
      <th scope="row"><code>strimzi-kafka-operator</code></th>
      <td>1.3.1</td>
      <td><a href="https://github.com/strimzi/strimzi-kafka-operator/blob/1.3.1/packaging/helm-charts/helm3/strimzi-kafka-operator/README.md" target="_blank" rel="noopener noreferrer">README</a></td>
      <td><a href="https://github.com/strimzi/strimzi-kafka-operator/blob/1.3.1/packaging/helm-charts/helm3/strimzi-kafka-operator/values.yaml" target="_blank" rel="noopener noreferrer">values.yaml</a></td>
    </tr>
  </tbody>
</table>

## External Prerequisite

cert-manager must be installed and healthy before `obaas-prereqs`, but it is
not a dependency of either OBaaS chart. The installation instructions pin
cert-manager v1.21.3. Use its
<a href="https://github.com/cert-manager/cert-manager/blob/v1.21.3/deploy/charts/cert-manager/README.template.md" target="_blank" rel="noopener noreferrer">README template</a>
and
<a href="https://github.com/cert-manager/cert-manager/blob/v1.21.3/deploy/charts/cert-manager/values.yaml" target="_blank" rel="noopener noreferrer">values.yaml</a>
when preparing overrides.

## Local Chart References

The local charts are the source of truth where OBaaS carries a chart or
customization in this repository:

- `gateway-helm` includes OBaaS-specific image pull secret handling. Its local
  chart takes precedence over the upstream Envoy Gateway chart.
- `signoz-dashboards` is an OBaaS chart and has no upstream chart reference.
- `oracle-database-operator` is vendored because there is no matching published
  upstream chart reference.

Inspect their exact README and values with:

```bash
helm show readme helm/infra-charts/obaas/charts/gateway-helm
helm show values helm/infra-charts/obaas/charts/gateway-helm

helm show readme helm/app-charts/signoz-dashboards
helm show values helm/app-charts/signoz-dashboards

helm show readme helm/infra-charts/obaas-prereqs/charts/oracle-database-operator-0.2.0.tgz
helm show values helm/infra-charts/obaas-prereqs/charts/oracle-database-operator-0.2.0.tgz
```

The top-level `obaas` and `obaas-prereqs` values remain authoritative for
OBaaS-specific defaults and overrides.
