---
title: Envoy Gateway
sidebar_position: 7
---

[Envoy Gateway](https://gateway.envoyproxy.io/) is an open-source, CNCF graduated implementation of the [Kubernetes Gateway API](https://gateway-api.sigs.k8s.io/). The Gateway API provides L4 and L7 routing in Kubernetes, iterating on the prior Kubernetes Ingress, Load Balancing, and Service Mesh APIs.

## Installing Envoy Gateway

Envoy Gateway is enabled by default and will be installed when `gateway-helm.enabled` is set to `true` in the `values.yaml` file. The default namespace for the Envoy Gateway is the chart installation namespace.

## Configuring the Envoy proxy

When Envoy Gateway and APISIX are enabled, the OBaaS Helm chart uses the
following defaults for the Envoy proxy.

```yaml
envoyProxy:
  externalTrafficPolicy: Cluster
  replicas: 3
  topologySpread:
    enabled: true
    topologyKey: kubernetes.io/hostname
    maxSkew: 1
    whenUnsatisfiable: ScheduleAnyway
  autoscaling:
    enabled: false
    minReplicas: 3
    maxReplicas: 6
    targetCPUUtilizationPercentage: 60
```

`Cluster` lets eligible load balancer backend nodes forward traffic to ready
Envoy proxies on other workers. Set `externalTrafficPolicy` to `Local` if you
require node-local forwarding or rely on client source-IP preservation. With
`Local` and a node-backed load balancer, workers without a ready local proxy
can fail the load balancer health check.

By default, the scheduler prefers placing the three proxies on separate
workers. `ScheduleAnyway` allows placement when an even spread is unavailable.
Set `topologySpread.enabled` to `false` to disable the constraint.

To scale Envoy based on CPU utilization, set `autoscaling.enabled` to `true`
and make sure the Kubernetes Metrics API provides CPU metrics. When autoscaling
is enabled, `minReplicas` and `maxReplicas` control the replica range.

On upgrades that adopt the new chart defaults, the Envoy Service switches
to `Cluster`. If your deployment relies on `Local`, set it explicitly in your
Helm values before upgrading.

## Admin UI

To access the Envoy Gateway Admin UI, use kubectl port-forward to create a secure channel to `deployment/envoy-gateway`. Run the following command to establish the secure tunnel (replace the example namespace `obaas-dev` with the namespace where Envoy Gateway is deployed):

```shell
kubectl port-forward -n obaas-dev deployment/envoy-gateway 19000:19000
```
