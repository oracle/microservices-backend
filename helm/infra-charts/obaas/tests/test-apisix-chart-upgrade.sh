#!/usr/bin/env bash
# Copyright (c) 2026, Oracle and/or its affiliates.
# Licensed under the Universal Permissive License v1.0 as shown at http://oss.oracle.com/licenses/upl.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHART_DIR="${CHART_DIR:-$(cd "${SCRIPT_DIR}/.." && pwd)}"
IMAGE_LIST="${CHART_DIR}/../tools/image_lists/k8s_images_27.1.0.txt"
RELEASE_NOTES="${CHART_DIR}/../../../docs-source/site/docs/rel_notes/index.mdx"
PUBLIC_RENDER="$(mktemp)"
PRIVATE_RENDER="$(mktemp)"

cleanup() {
  rm -f "${PUBLIC_RENDER}" "${PRIVATE_RENDER}"
}
trap cleanup EXIT

require_command() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "Missing required command: $1" >&2
    exit 1
  }
}

assert_contains() {
  local file="$1"
  local expected="$2"
  grep -Fq -- "${expected}" "${file}" || {
    echo "Expected ${file} to contain: ${expected}" >&2
    exit 1
  }
}

assert_not_contains() {
  local file="$1"
  local unexpected="$2"
  if grep -Fq -- "${unexpected}" "${file}"; then
    echo "Unexpected stale value in ${file}: ${unexpected}" >&2
    exit 1
  fi
}

require_command helm
require_command tar
require_command grep

assert_contains "${CHART_DIR}/Chart.yaml" 'version: "3.1.0"'
assert_contains "${CHART_DIR}/Chart.lock" 'version: 3.1.0'
assert_contains "${CHART_DIR}/values.yaml" 'tag: "3.21.0-ubuntu"'
assert_contains "${CHART_DIR}/examples/values-private-registry.yaml" 'tag: "3.21.0-ubuntu"'
assert_contains "${IMAGE_LIST}" 'docker.io/apache/apisix:3.21.0-ubuntu'
assert_contains "${RELEASE_NOTES}" '<tr><th scope="row">Apache APISIX</th><td><code>docker.io/apache/apisix</code></td><td>3.21.0-ubuntu</td></tr>'

CHART_METADATA="$(helm show chart "${CHART_DIR}/charts/apisix-3.1.0.tgz")"
grep -Fq -- 'version: 3.1.0' <<<"${CHART_METADATA}"
grep -Fq -- 'appVersion: 3.21.0' <<<"${CHART_METADATA}"

helm lint "${CHART_DIR}" -f "${CHART_DIR}/examples/values-default.yaml"
helm template apisix-upgrade-test "${CHART_DIR}" \
  --namespace apisix-upgrade-test \
  -f "${CHART_DIR}/examples/values-default.yaml" >"${PUBLIC_RENDER}"
helm template apisix-upgrade-test "${CHART_DIR}" \
  --namespace apisix-upgrade-test \
  -f "${CHART_DIR}/examples/values-private-registry.yaml" >"${PRIVATE_RENDER}"

assert_contains "${PUBLIC_RENDER}" 'image: "docker.io/apache/apisix:3.21.0-ubuntu"'
assert_contains "${PRIVATE_RENDER}" 'image: "myregistry.example.com/apache/apisix:3.21.0-ubuntu"'
assert_contains "${PUBLIC_RENDER}" 'name: apisix-admin-credentials'
assert_contains "${PUBLIC_RENDER}" 'name: APISIX_ADMIN_KEY'
assert_contains "${PRIVATE_RENDER}" 'image: myregistry.example.com/alpine/k8s:1.36.4'
assert_contains "${PUBLIC_RENDER}" 'kind: Deployment'
assert_contains "${PUBLIC_RENDER}" 'name: apisix-upgrade-test'
assert_contains "${PUBLIC_RENDER}" 'tracing: true'
assert_contains "${PRIVATE_RENDER}" 'tracing: true'
assert_contains "${PUBLIC_RENDER}" 'set_ngx_var: true'
assert_contains "${PRIVATE_RENDER}" 'set_ngx_var: true'
assert_contains "${PUBLIC_RENDER}" 'opentelemetry_trace_id'
assert_contains "${PRIVATE_RENDER}" 'opentelemetry_trace_id'
assert_contains "${PUBLIC_RENDER}" 'access_log_format_escape: json'
assert_contains "${PRIVATE_RENDER}" 'access_log_format_escape: json'
assert_not_contains "${PUBLIC_RENDER}" 'apache/apisix:3.16.0-ubuntu'
assert_not_contains "${PRIVATE_RENDER}" 'apache/apisix:3.16.0-ubuntu'
assert_not_contains "${PUBLIC_RENDER}" 'edd1c9f034335f136f87ad84b625c8f1'
assert_not_contains "${PUBLIC_RENDER}" '4054f7cf07e344346cd3f287985e76a2'

echo "APISIX chart upgrade regression test passed"
