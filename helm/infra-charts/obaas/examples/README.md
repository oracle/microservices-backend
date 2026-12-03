# OBaaS Helm Chart - Example Configurations

This directory contains example values files demonstrating different configuration scenarios for the OBaaS Helm chart.

## Available Examples

### 1. Default Configuration (`values-default.yaml`)

Minimal configuration with no overrides. Envoy Gateway is enabled by default, and all enabled subcharts deploy to the release namespace.

**Use case:** Quick start, development, testing

**Installation:**
```bash
helm upgrade --install obaas . -f examples/values-default.yaml -n obaas --create-namespace
```

### 2. Multi-Tenant Setup (`values-tenant1.yaml`, `values-tenant2.yaml`)

Configure credentials for each tenant and install each release in its own namespace.

**Use case:** Multi-tenant deployments, namespace isolation, multiple independent OBaaS instances

**Installation:**
```bash
# Install first tenant
helm upgrade --install obaas-tenant1 . -n tenant1 -f examples/values-tenant1.yaml --create-namespace

# Install second tenant
helm upgrade --install obaas-tenant2 . -n tenant2 -f examples/values-tenant2.yaml --create-namespace
```

### 3. Existing ADB Configuration (`values-existing-adb.yaml`)

Configure OBaaS to use an existing OCI Autonomous Database (ADB-S) instead of deploying a database container.

**Use case:** Production deployments using a pre-provisioned OCI Autonomous Database

**Prerequisites:**
1. Obtain an OCI API Key and create the k8s configmap/secret:
```bash
python3 tools/oci_config.py --namespace NAMESPACE [--config CONFIG] [--profile PROFILE]
```

2. Create the privileged authentication secret for the ADMIN user:
```bash
kubectl -n NAMESPACE create secret generic db-priv-authn \
  --from-literal=username=ADMIN \
  --from-literal=password=<ADMIN PASSWORD> \
  --from-literal=service=<DBNAME>_TP
```

**Installation:**
```bash
helm upgrade --install obaas . \
  -n NAMESPACE \
  -f examples/values-existing-adb.yaml \
  --set database.oci.ocid=<ADB_OCID>
```

### 4. SIDB-FREE Database (`values-sidb-free.yaml`)

Example configuration for using Oracle Database Free as a container in the cluster. This is the default database type.

**Use case:** Development, testing, standalone deployments

**Installation:**
```bash
helm upgrade --install obaas . -f examples/values-sidb-free.yaml -n obaas --create-namespace
```

SIDB-FREE and ADB-FREE persistent storage is enabled by default. The database
PVC uses the cluster default StorageClass unless you select a storage class
appropriate for a single-writer database volume:

```yaml
database:
  persistence:
    enabled: true
    storageClass: "fast-ssd"
    size: 250Gi
```

Set `database.persistence.enabled: false` only when ephemeral database data is
acceptable. OBaaS deletes PVCs during
Helm uninstall by default (`global.cleanupPVCs: true`). To retain the database
PVC when the release is removed, set `global.cleanupPVCs: false`.

### 5. SigNoz Existing Secret (`values-signoz-existing-secret.yaml`)

Use a pre-existing Kubernetes secret for SigNoz admin authentication instead of auto-generating one.

**Use case:** GitOps workflows, pre-provisioned credentials

**Installation:**
```bash
# Create the secret first
kubectl create secret generic my-signoz-secret \
  --from-literal=email=admin@mydomain.com \
  --from-literal=password=my-secure-password \
  -n obaas

# Install with the example
helm upgrade --install obaas . -f examples/values-signoz-existing-secret.yaml -n obaas
```

### 6. Kafka Enabled Configuration (`values-kafka.yaml`)

Create a Strimzi-managed Kafka cluster in the OBaaS release namespace, with full Kafka
observability in SigNoz (the "Kafka Server Monitoring Dashboard") included by default.

**Use case:** Kafka integration testing, CloudBank Helidon producer/consumer workloads, Kafka observability validation

**Prerequisites:**
1. Install `obaas-prereqs` once per cluster.
2. Keep `strimzi-kafka-operator` enabled in `obaas-prereqs`.
3. Ensure the Strimzi operator watches the OBaaS release namespace.

**Installation:**
```bash
helm upgrade --install obaas . \
  -f examples/values-kafka.yaml \
  -n obaas \
  --create-namespace
```

With release name `obaas`, Kafka clients can use `obaas-kafka-cluster-kafka-bootstrap:9092`.
The chart also creates the stable alias `kafka-bootstrap:9092`.

### 7. Coherence Enabled Configuration (`values-coherence.yaml`)

Create a three-member Coherence cluster managed by the Coherence Operator in the OBaaS release namespace.

**Use case:** Coherence integration testing and development workloads that require a distributed cache or data grid

**Prerequisites:**
1. Install `obaas-prereqs` once per cluster.
2. Keep `coherence-operator` enabled in `obaas-prereqs`.
3. Ensure the Coherence Operator watches the OBaaS release namespace.

**Installation:**
```bash
helm upgrade --install obaas . \
  -f examples/values-coherence.yaml \
  -n obaas \
  --create-namespace
```

Set `coherence.name` to a DNS-compatible name unique within the release
namespace. This example uses `mysample-cluster`; replace it with the name for
your cluster. Verify it and its members with:

```bash
kubectl get coherence <coherence-cluster-name> -n obaas
kubectl get pods -n obaas
```

The example is ephemeral. Add `coherence.coherence.persistence` with a suitable
StorageClass and volume size when durable Coherence data is required.

### 8. Private Registry Configuration (`values-private-registry.yaml`)

Use a private container registry for all images with authentication.

**Use case:** Air-gapped environments, corporate registries, security compliance

**Prerequisites:**
1. Mirror all required images to your private registry
2. Create image pull secret:
```bash
kubectl create secret docker-registry myregistry-secret \
  --docker-server=myregistry.example.com \
  --docker-username=<username> \
  --docker-password=<password> \
  --docker-email=<email>
```

**Installation:**
```bash
helm upgrade --install obaas . -f examples/values-private-registry.yaml
```

## Customizing Examples

You can combine examples or create your own custom values file:

```bash
# Combine multi-tenant and private registry configurations
helm upgrade --install obaas-tenant1 . \
  -f examples/values-tenant1.yaml \
  -f examples/values-private-registry.yaml \
  -n tenant1 --create-namespace
```

Or create a custom values file that extends an example:

```yaml
# my-custom-values.yaml
global:
  imagePullSecrets:
    - myregistry-secret

# Disable components you don't need
ai-optimizer:
  enabled: false

signoz:
  enabled: false
```

## Namespace Details

All obaas chart components deploy to the release namespace (specified with `-n` flag during install). There is no `global.namespace` override.

## Image Registry Override Details

Each subchart has its own image configuration that must be explicitly set for private registries.

### Subcharts with Separate Registry Field
These subcharts have a dedicated registry field (set to your registry URL):
- **signoz**: `global.imageRegistry`
- **apisix etcd**: `apisix.etcd.image.registry`

### OBaaS Components Requiring Full Repository Path
These components require the full image path including registry in their `image.repository`:
- **eureka**, **admin-server**, **otmm**, **oracle-database-exporter**
- **database** (for SIDB-FREE/ADB-FREE)
- **apisix**: `apisix.image.repository`, `apisix.initContainer.image`

**Note:** Image pull secrets are propagated to subcharts via `global.imagePullSecrets`.

See `values-private-registry.yaml` for complete examples.

**Note:** Cluster-singleton prerequisites (cert-manager, external-secrets, metrics-server, kube-state-metrics, strimzi-kafka-operator, coherence-operator) have their own image configuration in the `obaas-prereqs` chart.

## More Information

For complete configuration options, see the main `values.yaml` file and individual subchart documentation.
