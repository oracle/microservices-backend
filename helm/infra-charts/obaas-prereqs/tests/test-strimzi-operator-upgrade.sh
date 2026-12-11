#!/usr/bin/env bash
# Copyright (c) 2026, Oracle and/or its affiliates.
# Licensed under the Universal Permissive License v1.0 as shown at http://oss.oracle.com/licenses/upl.
#
# Verifies the Strimzi Kafka Operator 1.3.1 dependency, images, v1 CRDs,
# documentation, and public/private-registry Helm renders. This is a local
# regression test and does not connect to a Kubernetes cluster.
#
# Run from the repository root:
#   helm/infra-charts/obaas-prereqs/tests/test-strimzi-operator-upgrade.sh
#
# Requires: bash, Helm, grep, and tar.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHART_DIR="${CHART_DIR:-$(cd "${SCRIPT_DIR}/.." && pwd)}"
INFRA_DIR="$(cd "${CHART_DIR}/.." && pwd)"
REPO_ROOT="$(cd "${INFRA_DIR}/../.." && pwd)"
ARCHIVE="${CHART_DIR}/charts/strimzi-kafka-operator-helm-3-chart-1.3.1.tgz"
IMAGE_LIST="${INFRA_DIR}/tools/image_lists/k8s_images_27.1.0.txt"
RELEASE_NOTES="${REPO_ROOT}/docs-source/site/docs/rel_notes/index.mdx"
OVERVIEW="${REPO_ROOT}/docs-source/site/docs/platform/strimzi_operator/index.md"
UPGRADE_DOC="${REPO_ROOT}/docs-source/site/docs/platform/strimzi_operator/upgrade.md"
PUBLIC_RENDER="$(mktemp /private/tmp/obaas-prereqs-strimzi-public.XXXXXX.yaml)"
PRIVATE_RENDER="$(mktemp /private/tmp/obaas-prereqs-strimzi-private.XXXXXX.yaml)"

cleanup() {
  rm -f "${PUBLIC_RENDER}" "${PRIVATE_RENDER}"
}
trap cleanup EXIT

fail() {
  echo "Strimzi Kafka Operator upgrade regression test failed: $*" >&2
  exit 1
}

require_command() {
  command -v "$1" >/dev/null 2>&1 || fail "missing required command: $1"
}

assert_contains() {
  local file="$1"
  local expected="$2"
  grep -Fq -- "${expected}" "${file}" || fail "${file} does not contain: ${expected}"
}

assert_not_contains() {
  local file="$1"
  local unexpected="$2"
  if grep -Fq -- "${unexpected}" "${file}"; then
    fail "${file} contains stale value: ${unexpected}"
  fi
}

require_command helm
require_command grep
require_command tar

assert_contains "${CHART_DIR}/Chart.yaml" 'version: "1.3.1"'
assert_contains "${CHART_DIR}/Chart.lock" 'version: 1.3.1'
assert_contains "${CHART_DIR}/values.yaml" 'defaultImageTag: 1.3.1'
assert_contains "${CHART_DIR}/examples/values-private-registry.yaml" 'defaultImageTag: 1.3.1'
assert_contains "${IMAGE_LIST}" 'quay.io/strimzi/operator:1.3.1'
assert_contains "${IMAGE_LIST}" 'quay.io/strimzi/kafka:1.3.1-kafka-4.3.1'
assert_contains "${IMAGE_LIST}" 'quay.io/strimzi/buildah:1.3.1'
assert_contains "${IMAGE_LIST}" 'quay.io/strimzi/maven-builder:1.3.1'
assert_contains "${IMAGE_LIST}" 'quay.io/strimzi/kafka-bridge:1.2.1'
assert_contains "${RELEASE_NOTES}" '<td>1.3.1-kafka-4.3.1</td>'
assert_contains "${RELEASE_NOTES}" '<td>1.3.1</td>'
assert_contains "${OVERVIEW}" 'apiVersion: kafka.strimzi.io/v1'
assert_contains "${OVERVIEW}" 'quay.io/strimzi/kafka:1.3.1-kafka-4.3.1'
assert_not_contains "${OVERVIEW}" 'apiVersion: kafka.strimzi.io/v1beta2'
assert_not_contains "${OVERVIEW}" 'quay.io/strimzi/kafka:0.45.0-kafka-3.9.0'
assert_contains "${UPGRADE_DOC}" 'strimzi-crds-1.3.1.yaml'
assert_contains "${UPGRADE_DOC}" 'Kaniko has been removed'

[[ -f "${ARCHIVE}" ]] || fail "vendored chart archive is missing: ${ARCHIVE}"
[[ "$(helm show chart "${ARCHIVE}" | awk '$1 == "version:" {print $2}')" == "1.3.1" ]] \
  || fail "vendored archive metadata is not chart 1.3.1"
[[ "$(helm show chart "${ARCHIVE}" | awk '$1 == "appVersion:" {print $2}')" == "1.3.1" ]] \
  || fail "vendored archive metadata is not operator 1.3.1"

CRD_CONTENT="$(tar -xOf "${ARCHIVE}" strimzi-kafka-operator/crds/043-Crd-kafkatopic.yaml)"
grep -Fq -- 'name: v1' <<<"${CRD_CONTENT}" || fail "KafkaTopic CRD does not serve v1"
if grep -Fq -- 'name: v1beta2' <<<"${CRD_CONTENT}"; then
  fail "KafkaTopic CRD still contains v1beta2"
fi

helm lint "${CHART_DIR}" >/dev/null
helm template obaas-prereqs "${CHART_DIR}" \
  --namespace obaas-system >"${PUBLIC_RENDER}"
helm template obaas-prereqs "${CHART_DIR}" \
  --namespace obaas-system \
  -f "${CHART_DIR}/examples/values-private-registry.yaml" >"${PRIVATE_RENDER}"

assert_contains "${PUBLIC_RENDER}" 'image: quay.io/strimzi/operator:1.3.1'
assert_contains "${PUBLIC_RENDER}" '4.3.1=quay.io/strimzi/kafka:1.3.1-kafka-4.3.1'
assert_contains "${PUBLIC_RENDER}" 'value: quay.io/strimzi/buildah:1.3.1'
assert_contains "${PUBLIC_RENDER}" 'value: quay.io/strimzi/maven-builder:1.3.1'
assert_contains "${PUBLIC_RENDER}" 'value: "*"'
assert_contains "${PRIVATE_RENDER}" 'image: myregistry.example.com/strimzi/operator:1.3.1'
assert_contains "${PRIVATE_RENDER}" '4.3.1=myregistry.example.com/strimzi/kafka:1.3.1-kafka-4.3.1'
assert_not_contains "${PUBLIC_RENDER}" 'quay.io/strimzi/operator:1.2.0'
assert_not_contains "${PRIVATE_RENDER}" 'strimzi/operator:1.2.0'

echo "Strimzi Kafka Operator 1.3.1 upgrade regression test passed"
