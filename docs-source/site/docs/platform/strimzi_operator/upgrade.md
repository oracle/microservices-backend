---
title: Upgrade the Strimzi Kafka Operator
sidebar_label: Upgrade
sidebar_position: 2
---

# Upgrade the Strimzi Kafka Operator from 1.2.0 to 1.3.1

OBaaS upgrades the Strimzi Kafka Operator and its Helm chart from `1.2.0` to
`1.3.1`. The Kafka version remains `4.3.1`; this procedure does not upgrade the
Kafka protocol or metadata version. Upgrade Strimzi through the
`obaas-prereqs` chart instead of upgrading the operator independently.

:::warning

This upgrade is breaking only when existing Strimzi custom resources still use
an API older than `kafka.strimzi.io/v1`, or a Kafka Connect build depends on
Kaniko. Convert those resources before upgrading. Do not delete Strimzi CRDs to
resolve an upgrade problem because deleting a CRD also deletes its custom
resources.

:::

Review the upstream [Strimzi 1.3.1 release notes](https://github.com/strimzi/strimzi-kafka-operator/releases/tag/1.3.1)
and [supported versions](https://strimzi.io/downloads/) before upgrading.

## What changes

<table aria-label="Strimzi Kafka Operator 1.3.1 chart changes">
  <thead>
    <tr>
      <th scope="col">Component</th>
      <th scope="col">Previous</th>
      <th scope="col">New</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <th scope="row">Strimzi Helm chart and operator</th>
      <td>1.2.0</td>
      <td>1.3.1</td>
    </tr>
    <tr>
      <th scope="row">Kafka operand image</th>
      <td><code>quay.io/strimzi/kafka:1.2.0-kafka-4.3.1</code></td>
      <td><code>quay.io/strimzi/kafka:1.3.1-kafka-4.3.1</code></td>
    </tr>
    <tr>
      <th scope="row">Kafka version</th>
      <td>4.3.1</td>
      <td>4.3.1</td>
    </tr>
    <tr>
      <th scope="row">Kafka metadata version</th>
      <td>4.3-IV0</td>
      <td>4.3-IV0</td>
    </tr>
  </tbody>
</table>

Strimzi 1.3.1 requires Kubernetes 1.32 or later. OBaaS 27.1.0 requires
Kubernetes 1.36 or 1.37, so a supported OBaaS cluster satisfies this
requirement.

## Breaking changes to review

<table aria-label="Strimzi Kafka Operator 1.3.1 upgrade considerations">
  <thead>
    <tr>
      <th scope="col">Area</th>
      <th scope="col">Change and required action</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <th scope="row">Custom resource APIs</th>
      <td>Strimzi 1.3.1 supports only <code>v1</code>. Convert every Strimzi resource and verify that every Strimzi CRD stores only <code>v1</code> before applying the 1.3.1 CRDs.</td>
    </tr>
    <tr>
      <th scope="row">Kafka Connect builds</th>
      <td>Kaniko has been removed and Buildah is the only supported builder. Remove Kaniko-specific settings, including <code>additionalKanikoOptions</code>, and use <code>additionalBuildOptions</code> where required.</td>
    </tr>
    <tr>
      <th scope="row">Pod deletion</th>
      <td><code>UseBackgroundPodDeletion</code> is enabled by default. Test disruption handling and PodDisruptionBudgets. Disable the feature gate explicitly if the environment must retain foreground deletion behavior.</td>
    </tr>
    <tr>
      <th scope="row">Certificates</th>
      <td>PKCS12 certificate generation is deprecated but remains available in 1.3.1. Plan to migrate custom clients to PEM certificates before a future Strimzi release changes the default.</td>
    </tr>
  </tbody>
</table>

The Kafka, KafkaNodePool, KafkaTopic, and KafkaUser resources generated or
documented by OBaaS already use `kafka.strimzi.io/v1`. OBaaS does not provide a
KafkaConnect build that depends on Kaniko.

## Prepare for the upgrade

Confirm that the prerequisite release is deployed and record its values:

```shell
helm status <prereqs-release> -n <platform-system-namespace>

umask 077
helm get values <prereqs-release> \
  -n <platform-system-namespace> \
  -o yaml > prereqs-values.yaml
```

Back up the Strimzi resources managed by the cluster:

```shell
kubectl get kafka,kafkanodepool,kafkatopic,kafkauser,kafkaconnect,kafkaconnector,kafkabridge,kafkamirrormaker2,kafkarebalance \
  --all-namespaces \
  -o yaml > strimzi-resources-before-1.3.1.yaml
```

The backup can contain credentials or other sensitive configuration. Protect
it according to your secret-handling policy.

Check the API version of every live Strimzi resource:

```shell
kubectl get kafka,kafkanodepool,kafkatopic,kafkauser,kafkaconnect,kafkaconnector,kafkabridge,kafkamirrormaker2,kafkarebalance \
  --all-namespaces \
  -o jsonpath='{range .items[*]}{.apiVersion}{"\t"}{.kind}{"\t"}{.metadata.namespace}{"/"}{.metadata.name}{"\n"}{end}'
```

Every line must start with `kafka.strimzi.io/v1`. Convert older resources by
following the [Strimzi v1 migration procedure](https://strimzi.io/docs/operators/1.3.1/deploying#assembly-upgrade-str).

Also inspect the stored versions in every Strimzi CRD:

```shell
kubectl get crd \
  -l app=strimzi \
  -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.status.storedVersions}{"\n"}{end}'
```

Continue only when every result contains only `v1`. Audit all KafkaConnect
resources for Kaniko configuration before proceeding.

## Apply the 1.3.1 CRDs

Helm does not upgrade CRDs automatically when they are packaged in a chart's
`crds` directory. Apply the target CRD bundle before upgrading the operator:

```shell
kubectl apply \
  -f https://github.com/strimzi/strimzi-kafka-operator/releases/download/1.3.1/strimzi-crds-1.3.1.yaml

kubectl wait --for=condition=Established --timeout=5m \
  crd/kafkas.kafka.strimzi.io \
  crd/kafkaconnects.kafka.strimzi.io \
  crd/strimzipodsets.core.strimzi.io \
  crd/kafkatopics.kafka.strimzi.io \
  crd/kafkausers.kafka.strimzi.io \
  crd/kafkanodepools.kafka.strimzi.io \
  crd/kafkabridges.kafka.strimzi.io \
  crd/kafkaconnectors.kafka.strimzi.io \
  crd/kafkamirrormaker2s.kafka.strimzi.io \
  crd/kafkarebalances.kafka.strimzi.io
```

Resolve server-side validation or ownership errors before continuing. Do not
use a forced replacement and do not delete the CRDs.

## Run the upgrade

Use this checkout's prerequisite chart and pass the complete prepared values
file explicitly:

```shell
helm upgrade <prereqs-release> helm/infra-charts/obaas-prereqs \
  --namespace <platform-system-namespace> \
  -f prereqs-values.yaml \
  --wait \
  --timeout 30m
```

Do not use `--reuse-values`. The 1.3.1 operator reconciles managed resources
and can perform rolling updates to replace Strimzi 1.2.0 Kafka operand images.
Keep Kafka capacity and PodDisruptionBudgets healthy throughout the rollout.

## Verify the upgrade

Verify the Helm release and Cluster Operator image:

```shell
helm status <prereqs-release> -n <platform-system-namespace>

kubectl -n <platform-system-namespace> rollout status \
  deployment/strimzi-cluster-operator \
  --timeout=10m

kubectl -n <platform-system-namespace> get deployment \
  strimzi-cluster-operator \
  -o jsonpath='{.spec.template.spec.containers[0].image}{"\n"}'
```

The expected operator image is `quay.io/strimzi/operator:1.3.1`, or the
equivalent private-registry path.

Verify every managed Kafka resource and Pod:

```shell
kubectl get kafka,kafkanodepool -A
kubectl get pods -A -l strimzi.io/kind=Kafka
kubectl get kafkatopic,kafkauser,kafkaconnect,kafkaconnector -A
```

Every enabled Kafka cluster must return to `Ready`. Confirm that broker and
controller Pods are ready, topics and users reconcile, and representative
producers and consumers can exchange messages. Review the Cluster Operator and
Kafka logs for reconciliation, certificate, image-pull, and rolling-update
errors.

## Roll back

Do not roll back by deleting or replacing the 1.3.1 CRDs. Strimzi 1.2.0 and
1.3.1 both use the `v1` API, so leave the 1.3.1 CRDs installed while correcting
the operator release:

```shell
helm history <prereqs-release> -n <platform-system-namespace>

helm rollback <prereqs-release> <revision> \
  --namespace <platform-system-namespace> \
  --wait \
  --timeout 30m
```

Repeat the operator, Kafka readiness, producer, and consumer checks after the
rollback. If KafkaConnect builds have already been changed to Buildah, retain
those compatible definitions instead of restoring Kaniko-only configuration.
