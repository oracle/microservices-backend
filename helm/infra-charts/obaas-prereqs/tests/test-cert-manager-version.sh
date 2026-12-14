#!/usr/bin/env bash
# Copyright (c) 2026, Oracle and/or its affiliates.
# Licensed under the Universal Permissive License v1.0 as shown at http://oss.oracle.com/licenses/upl.
#
# Verifies that cert-manager v1.21.3 is used consistently in the OpenTofu
# configuration, installation documentation, release notes, and image list.
# This is a local consistency test and does not connect to a Kubernetes cluster.
#
# Run from the repository root:
#   helm/infra-charts/obaas-prereqs/tests/test-cert-manager-version.sh
#
# Requires: bash, grep, and rg.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../../../.." && pwd)"
TARGET_VERSION="v1.21.3"

assert_contains() {
  local file="$1"
  local expected="$2"
  grep -Fq -- "${expected}" "${file}" || {
    echo "Expected ${file} to contain: ${expected}" >&2
    exit 1
  }
}

assert_contains "${REPO_ROOT}/opentofu/modules/kubernetes/main.tf" \
  'version                          = "v1.21.3"'
assert_contains "${REPO_ROOT}/docs-source/site/docs/setup/helm/install.md" \
  '--version v1.21.3'
assert_contains "${REPO_ROOT}/docs-source/site/docs/setup/helm/chart-references.md" \
  '<td>v1.21.3</td>'
assert_contains "${REPO_ROOT}/helm/infra-charts/obaas-prereqs/README.md" \
  'releases/download/v1.21.3/cert-manager.yaml'
assert_contains "${REPO_ROOT}/AGENTS.md" '--version v1.21.3'

IMAGE_LIST="${REPO_ROOT}/helm/infra-charts/tools/image_lists/k8s_images_27.1.0.txt"
RELEASE_NOTES="${REPO_ROOT}/docs-source/site/docs/rel_notes/index.mdx"

for image in \
  cert-manager-acmesolver \
  cert-manager-cainjector \
  cert-manager-controller \
  cert-manager-startupapicheck \
  cert-manager-webhook; do
  assert_contains "${IMAGE_LIST}" "quay.io/jetstack/${image}:${TARGET_VERSION}"
  assert_contains "${RELEASE_NOTES}" "quay.io/jetstack/${image}"
done

if rg -n 'v1\.21\.(1|2)' \
  "${REPO_ROOT}/docs-source/site/docs/setup/helm/install.md" \
  "${REPO_ROOT}/docs-source/site/docs/setup/helm/chart-references.md" \
  "${REPO_ROOT}/helm/infra-charts/obaas-prereqs/README.md" \
  "${IMAGE_LIST}" \
  "${RELEASE_NOTES}" \
  "${REPO_ROOT}/AGENTS.md"; then
  echo "Found a stale cert-manager v1.21.1 or v1.21.2 reference" >&2
  exit 1
fi

echo "cert-manager version consistency test passed"
