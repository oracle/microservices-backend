# Copyright (c) 2026, Oracle and/or its affiliates.
# Licensed under the Universal Permissive License v1.0 as shown at http://oss.oracle.com/licenses/upl.
"""Install bundled dashboards and alert rules through the SigNoz API."""

import hashlib
import json
import os
import re
from pathlib import Path
import sys
import time
from urllib.error import HTTPError, URLError
from urllib.parse import quote, urlencode
from urllib.request import Request, urlopen
from uuid import UUID


class DashboardAPIUnavailable(Exception):
    """Older SigNoz serves the frontend HTML for unknown API routes."""


def request(url, method="GET", payload=None, token=None):
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    body = None if payload is None else json.dumps(payload).encode()
    with urlopen(Request(url, data=body, headers=headers, method=method), timeout=30) as response:
        content = response.read()
        if response.headers.get_content_type() == "text/html":
            raise DashboardAPIUnavailable("Endpoint returned frontend HTML instead of API JSON")
        return json.loads(content) if content else None


def wait_until_ready(url):
    while True:
        try:
            request(f"{url}/api/v1/health?live=1")
            print("SigNoz ready", flush=True)
            return
        except (URLError, TimeoutError, DashboardAPIUnavailable):
            print("Waiting for SigNoz...", flush=True)
            time.sleep(5)


def login(url, auth):
    email = (auth / "email").read_text().strip()
    password = (auth / "password").read_text().rstrip("\r\n")
    org_path = auth / "orgID"
    org_id = org_path.read_text().strip() if org_path.exists() else ""
    if not org_id:
        context = request(f"{url}/api/v2/sessions/context?" + urlencode({"email": email}))
        orgs = context["data"]["orgs"]
        if len(orgs) != 1:
            raise ValueError(
                f"Expected one organization for the configured email; found {len(orgs)}. "
                "Set orgID in the credential secret to select one explicitly."
            )
        org_id = orgs[0]["id"]
    UUID(org_id)
    response = request(f"{url}/api/v2/sessions/email_password", method="POST", payload={
        "email": email, "password": password, "orgID": org_id,
    })
    token = response.get("data", response).get("accessToken")
    if not isinstance(token, str) or not token:
        raise ValueError("SigNoz login returned no access token")
    print("Login successful", flush=True)
    return token


def load_dashboards(directory):
    dashboards = {}
    for path in sorted(directory.glob("*.json")):
        dashboard = json.loads(path.read_text())
        if dashboard.get("schemaVersion") == "v6":
            title = dashboard.get("spec", {}).get("display", {}).get("name")
        elif "schemaVersion" not in dashboard and dashboard.get("version") in ("v4", "v5"):
            title = dashboard.get("title")
        else:
            raise ValueError(f"{path.name}: expected a V1 (v4/v5) or V2 (v6) dashboard export")
        if not isinstance(title, str) or not title.strip():
            raise ValueError(f"{path.name}: missing dashboard title")
        if title in dashboards:
            raise ValueError(f"Duplicate dashboard title: {title}")
        dashboards[title] = dashboard
    return dashboards


ALERT_OWNER_LABEL = "obaas_helm_owner"


def inventory_rule(entry):
    """Convert the supported schemaVersion 1 PromQL inventory into a v2 rule."""
    condition = entry["condition"]
    evaluation = entry["evaluation"]
    notification = entry["notification"]
    # These inventory settings lack the extra parameters required by the API
    # when enabled. Reject them rather than silently choose new alert behavior.
    if (entry["queryType"] != "promql" or condition["windowType"] != "Rolling"
            or condition["operator"] != "ABOVE" or condition["occurrence"] != "AT LEAST ONCE"
            or evaluation["unit"] != "Minutes"
            or evaluation["alertOnNoData"] is not False
            or evaluation["minimumDataRequired"] is not False
            or notification["repeat"] is not False):
        raise ValueError("Unsupported inventory settings; use a native SigNoz API rule for this alert")
    window = re.fullmatch(r"Last ([1-9][0-9]*) minutes?", condition["window"], re.IGNORECASE)
    if (not window or type(evaluation["every"]) is not int or evaluation["every"] <= 0
            or type(entry["enabled"]) is not bool
            or not isinstance(entry["query"], str) or not entry["query"].strip()
            or not isinstance(condition["query"], str) or not condition["query"].strip()
            or not isinstance(condition["thresholdName"], str) or not condition["thresholdName"].strip()
            or type(condition["thresholdValue"]) not in (int, float)
            or not isinstance(notification["channel"], str) or not notification["channel"].strip()
            or not isinstance(notification["message"], str)
            or not isinstance(notification["groupBy"], list)
            or not all(isinstance(label, str) for label in notification["groupBy"])):
        raise ValueError("Invalid inventory query, threshold, timing, enabled state, or notification settings")
    return {
        "alert": entry["name"], "disabled": not entry["enabled"],
        "schemaVersion": "v2alpha1", "version": "v5",
        "alertType": "METRIC_BASED_ALERT", "ruleType": "promql_rule",
        "labels": entry.get("labels", {}),
        "annotations": {"description": notification["message"]},
        "condition": {
            "compositeQuery": {
                "queryType": "promql", "panelType": "graph",
                "queries": [{"type": "promql", "spec": {
                    "name": condition["query"], "query": entry["query"],
                }}],
            },
            "selectedQueryName": condition["query"],
            "alertOnAbsent": False, "requireMinPoints": False,
            "thresholds": {"kind": "basic", "spec": [{
                "name": condition["thresholdName"], "op": "above",
                "matchType": "at_least_once", "target": condition["thresholdValue"],
                "channels": [notification["channel"]],
            }]},
        },
        "evaluation": {"kind": "rolling", "spec": {
            "evalWindow": f"{window[1]}m", "frequency": f"{evaluation['every']}m",
        }},
        "notificationSettings": {
            "groupBy": notification["groupBy"], "renotify": {"enabled": False}, "usePolicy": False,
        },
    }


def load_alerts(directory, owner):
    alerts = {}
    for path in sorted(directory.glob("*.json")):
        document = json.loads(path.read_text())
        if not isinstance(document, dict):
            raise ValueError(f"{path.name}: expected a SigNoz rule or schemaVersion 1 inventory")
        if "alerts" in document:
            if type(document.get("schemaVersion")) is not int or document["schemaVersion"] != 1:
                raise ValueError(f"{path.name}: unsupported inventory schemaVersion")
            entries = document["alerts"]
            if not isinstance(entries, list) or not entries or not all(isinstance(e, dict) for e in entries):
                raise ValueError(f"{path.name}: alerts must be a non-empty array of objects")
            try:
                rules = [inventory_rule(entry) for entry in entries]
            except (KeyError, TypeError, ValueError) as error:
                raise ValueError(f"{path.name}: invalid or unsupported alert inventory: {error}") from error
        else:
            rules = [document]
        for rule in rules:
            name = rule.get("alert")
            if not isinstance(name, str) or not name.strip() or not isinstance(rule.get("condition"), dict):
                raise ValueError(f"{path.name}: expected a SigNoz rule with alert and condition fields")
            if name in alerts:
                raise ValueError(f"Duplicate alert name: {name}")
            labels = rule.setdefault("labels", {})
            if not isinstance(labels, dict):
                raise ValueError(f"{path.name}: labels must be an object")
            if labels.get(ALERT_OWNER_LABEL, owner) != owner:
                raise ValueError(f"{path.name}: reserved ownership label conflicts with this release")
            labels[ALERT_OWNER_LABEL] = owner
            # API read responses include server-managed fields that are not write input.
            for field in ("id", "state", "createdAt", "updatedAt", "createdBy", "updatedBy"):
                rule.pop(field, None)
            alerts[name] = rule
    return alerts


def list_alerts(url, token):
    endpoint = f"{url}/api/v3/rules?limit=200"
    try:
        page = request(f"{endpoint}&offset=0", token=token)["data"]
    except (DashboardAPIUnavailable, HTTPError) as error:
        if isinstance(error, HTTPError) and error.code not in (404, 405, 501):
            raise
        records = request(f"{url}/api/v2/rules", token=token)["data"]
        if not isinstance(records, list):
            raise ValueError("Invalid V2 alert rule list response")
        return records

    existing = []
    while True:
        records = page["rules"]
        if not isinstance(records, list) or type(page["total"]) is not int or page["total"] < 0:
            raise ValueError("Invalid V3 alert rule list response")
        existing.extend(records)
        if len(existing) >= page["total"]:
            return existing
        if not records:
            raise ValueError("Alert rule listing ended before its reported total")
        page = request(f"{endpoint}&offset={len(existing)}", token=token)["data"]


def reconcile_alerts(url, token, alerts, owner):
    existing = list_alerts(url, token)
    matches = {}
    # Check every match before changing any rule. Never adopt an unrelated rule.
    for rule in existing:
        name = rule["alert"]
        if name not in alerts:
            continue
        if name in matches or rule.get("labels", {}).get(ALERT_OWNER_LABEL) != owner:
            raise ValueError(f"Ambiguous or unmanaged existing alert: {name}")
        matches[name] = quote(rule["id"], safe="")
    for name, rule in alerts.items():
        rule_id = matches.get(name)
        endpoint = f"{url}/api/v2/rules" + (f"/{rule_id}" if rule_id else "")
        print(f"{'Updating' if rule_id else 'Creating'} alert: {name}", flush=True)
        request(endpoint, method="PUT" if rule_id else "POST", payload=rule, token=token)


def list_dashboards(url, token):
    # OBaaS 2.1.0 / SigNoz v0.113 serves HTML, not 404, for the unknown V2 route.
    try:
        page = request(f"{url}/api/v2/dashboards?limit=200&offset=0", token=token)["data"]
    except (DashboardAPIUnavailable, HTTPError) as error:
        if isinstance(error, HTTPError) and error.code not in (404, 405, 501):
            raise
        records = request(f"{url}/api/v1/dashboards", token=token)["data"]
        if not isinstance(records, list):
            raise ValueError("Invalid V1 dashboard list response")
        return "v1", records

    # Fetch all pages before checking for titles and ownership.
    existing = []
    offset = 0
    while True:
        records = page["dashboards"]
        if not isinstance(records, list) or type(page["total"]) is not int or page["total"] < 0:
            raise ValueError("Invalid V2 dashboard list response")
        existing.extend(records)
        offset += len(records)
        if offset >= page["total"]:
            break
        if not records:
            raise ValueError("Dashboard listing ended before its reported total")
        page = request(f"{url}/api/v2/dashboards?limit=200&offset={offset}", token=token)["data"]
    return "v2", existing


DASHBOARD_OWNER_TAG = "obaas_helm_owner"
DASHBOARD_LEGACY_CONTENT_TAG = "obaas_helm_v1_content"
DASHBOARD_IMPORT_TAGS = (DASHBOARD_OWNER_TAG, DASHBOARD_LEGACY_CONTENT_TAG)


def dashboard_tag_values(tags, key):
    if not tags:
        return []
    if isinstance(tags[0], dict):
        return [tag["value"] for tag in tags if tag["key"] == key]
    prefix = key + ":"
    return [tag[len(prefix):] for tag in tags if tag.startswith(prefix)]


def dashboard_adoptions(dashboards):
    adoptions = json.loads(os.environ.get("SIGNOZ_DASHBOARD_ADOPT", "{}"))
    if not isinstance(adoptions, dict):
        raise ValueError("dashboardAdopt must map dashboard titles to SigNoz IDs")
    for title, dashboard_id in adoptions.items():
        if title not in dashboards:
            raise ValueError(f"dashboardAdopt title is not supplied for import: {title}")
        if not isinstance(dashboard_id, str):
            raise ValueError(f"dashboardAdopt requires a SigNoz dashboard UUID: {title}")
        adoptions[title] = str(UUID(dashboard_id))
    return adoptions


def dashboard_operations(url, token, dashboards, owner, adoptions):
    api_version, existing = list_dashboards(url, token)
    print(f"Using SigNoz dashboards API {api_version}", flush=True)

    # SigNoz restricts V2 tag values to 32 characters.
    owner_tag = hashlib.sha256(owner.encode()).hexdigest()[:32]
    matches = {}
    for record in existing:
        data = record["data"] if api_version == "v1" else record
        title = (data.get("title") if api_version == "v1"
                 else data.get("spec", {}).get("display", {}).get("name"))
        if title not in dashboards:
            continue
        if title in matches:
            raise ValueError(f"Ambiguous existing dashboard: {title}")
        matches[title] = (record, data.get("tags") or [])

    operations = []
    for title, dashboard in dashboards.items():
        native_v2 = dashboard.get("schemaVersion") == "v6"
        if api_version == "v1" and native_v2:
            raise ValueError("This SigNoz instance requires V1 exports (version v4/v5); V2/v6 files cannot be imported")

        payload = dashboard.copy()
        tags = payload.get("tags") or []
        # Exports can include importer tags from another release.
        if native_v2:
            tags = [tag for tag in tags if tag["key"] not in DASHBOARD_IMPORT_TAGS]
        else:
            tags = [tag for tag in tags if tag.partition(":")[0] not in DASHBOARD_IMPORT_TAGS]

        record, existing_tags = matches.get(title, (None, []))
        owners = dashboard_tag_values(existing_tags, DASHBOARD_OWNER_TAG)
        adopt_id = adoptions.get(title)
        if adopt_id and (record is None or record["id"] != adopt_id):
            raise ValueError(f"dashboardAdopt ID does not match the existing dashboard titled {title}")
        if record is not None and owners != [owner_tag] and (owners or not adopt_id):
            raise ValueError(f"Unmanaged existing dashboard: {title}. Use dashboardAdopt for a dashboard you own.")

        endpoint = f"{url}/api/{api_version}/dashboards"
        if record is not None:
            endpoint += "/" + quote(record["id"], safe="")

        if native_v2:
            # V2 updates reject read-only export fields and require the stored immutable name.
            fields = ("schemaVersion", "image", "name", "tags", "spec", "generateName")
            payload = {key: payload[key] for key in fields if key in payload}
            payload["tags"] = tags + [{"key": DASHBOARD_OWNER_TAG, "value": owner_tag}]
            if record is not None:
                payload["name"] = record["name"]
                payload.pop("generateName", None)
        else:
            for field in ("id", "createdAt", "lastUpdatedTime", "createdBy", "lastUpdatedBy"):
                payload.pop(field, None)
            payload["tags"] = tags + [f"{DASHBOARD_OWNER_TAG}:{owner_tag}"]
            if api_version == "v2":
                # V2 only converts legacy exports on POST. Skip unchanged legacy input on upgrades.
                content = json.dumps(payload, sort_keys=True, separators=(",", ":"))
                content_tag = hashlib.sha256(content.encode()).hexdigest()[:32]
                if record is not None:
                    previous_content = dashboard_tag_values(existing_tags, DASHBOARD_LEGACY_CONTENT_TAG)
                    if owners == [owner_tag] and previous_content == [content_tag]:
                        print(f"Dashboard already imported from unchanged V1 export: {title}", flush=True)
                        continue
                    raise ValueError(f"Updating {title} on SigNoz's V2 API requires a V2/v6 export")
                payload["tags"].append(f"{DASHBOARD_LEGACY_CONTENT_TAG}:{content_tag}")
        operations.append((title, endpoint, "PUT" if record is not None else "POST", payload))
    return operations


def reconcile_dashboards(token, operations):
    for title, endpoint, method, payload in operations:
        print(f"{'Updating' if method == 'PUT' else 'Creating'} dashboard: {title}", flush=True)
        request(endpoint, method=method, payload=payload, token=token)
    print("SigNoz dashboard setup complete", flush=True)


def main():
    # Validate every local file before changing anything in SigNoz.
    dashboards = load_dashboards(Path("/dashboards"))
    owner = os.environ["SIGNOZ_IMPORT_OWNER"]
    adoptions = dashboard_adoptions(dashboards)
    alerts = load_alerts(Path("/alerts"), owner)
    if not dashboards and not alerts:
        raise ValueError("No dashboard or alert JSON files found")
    url = os.environ["SIGNOZ_URL"].rstrip("/")
    wait_until_ready(url)
    token = login(url, Path("/signoz-authn"))
    operations = dashboard_operations(url, token, dashboards, owner, adoptions) if dashboards else []
    if alerts:
        reconcile_alerts(url, token, alerts, owner)
    if dashboards:
        reconcile_dashboards(token, operations)


if __name__ == "__main__":
    try:
        main()
    except HTTPError as error:
        # Do not print response bodies that could contain authentication data.
        print(f"SigNoz API request failed: HTTP {error.code}", file=sys.stderr)
        sys.exit(1)

    except ValueError as error:
        print(f"SigNoz setup failed: {error}", file=sys.stderr)
        sys.exit(1)

    except (KeyError, TypeError, OSError, DashboardAPIUnavailable):
        print("SigNoz setup failed: invalid setup input, API response, or connection", file=sys.stderr)
        sys.exit(1)
