#!/usr/bin/env bash
# Copyright (c) 2026, Oracle and/or its affiliates.
# Licensed under the Universal Permissive License v1.0 as shown at http://oss.oracle.com/licenses/upl.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHART_DIR="${CHART_DIR:-$(cd "${SCRIPT_DIR}/.." && pwd)}"
OUTPUT=$(mktemp)
ERROR_OUTPUT=$(mktemp)
trap 'rm -f "$OUTPUT" "$ERROR_OUTPUT"' EXIT

render_database_templates() {
  helm template "$1" "$CHART_DIR" "${@:2}" \
    --show-only templates/database/auth-secret.yaml \
    --show-only templates/database/init-job.yaml \
    --show-only templates/database/init-configmap.yaml
}

# An existing application user opts out of privileged database initialization.
render_database_templates external-other \
  --set database.type=OTHER \
  --set database.other.dsn=db.example.com:1521/service \
  --set database.authN.secretName=app-db > "$OUTPUT"
if rg -q 'kind: (Job|ConfigMap)|PRIV_USERNAME' "$OUTPUT"; then
  echo 'OTHER rendered privileged database initialization without privAuthN.secretName' >&2
  exit 1
fi

render_database_templates external-adb \
  --set database.type=ADB-S \
  --set database.authN.secretName=app-db > "$OUTPUT"
if rg -q 'kind: (Job|ConfigMap)|PRIV_USERNAME' "$OUTPUT"; then
  echo 'ADB-S rendered privileged database initialization without privAuthN.secretName' >&2
  exit 1
fi

# Providing privileged credentials opts in to initialization.
render_database_templates initialized-other \
  --set database.type=OTHER \
  --set database.other.dsn=db.example.com:1521/service \
  --set database.authN.secretName=app-db \
  --set database.privAuthN.secretName=admin-db > "$OUTPUT"
rg -q 'kind: Job' "$OUTPUT"
rg -q 'kind: ConfigMap' "$OUTPUT"
rg -q 'name: PRIV_USERNAME' "$OUTPUT"
rg -q 'name: admin-db' "$OUTPUT"

# Without privileged initialization, existing application credentials are required.
if render_database_templates invalid-other \
  --set database.type=OTHER \
  --set database.other.dsn=db.example.com:1521/service > "$OUTPUT" 2> "$ERROR_OUTPUT"; then
  echo 'OTHER rendered without either authN.secretName or privAuthN.secretName' >&2
  exit 1
fi
rg -q 'authN.secretName is REQUIRED when privAuthN.secretName is not specified' "$ERROR_OUTPUT"

echo 'External database initialization render checks passed.'
