"""Regression tests for in-place SigNoz dashboard reconciliation."""

import json
from pathlib import Path
import runpy
from unittest.mock import Mock, patch

import pytest


IMPORTER = Path(__file__).resolve().parents[1] / "app-charts/signoz-dashboards/scripts/import-dashboards.py"
DASHBOARD_ID = "01234567-89ab-4cde-8123-456789abcdef"
URL = "http://signoz:8080"
OWNER = "example/dashboards"
TITLE = "Overview"


@pytest.fixture
def importer():
    functions = runpy.run_path(str(IMPORTER))
    return functions["dashboard_operations"].__globals__


def v2_record(tags):
    return {
        "id": DASHBOARD_ID,
        "name": "existing-internal-name",
        "spec": {"display": {"name": TITLE}},
        "tags": tags,
    }


def test_v2_create_then_put_keeps_id_and_internal_name(importer):
    dashboard = {
        "schemaVersion": "v6",
        "name": "exported-name",
        "generateName": True,
        "id": "exported-id",
        "spec": {"display": {"name": TITLE}},
    }
    operations = importer["dashboard_operations"]
    request = Mock()
    with patch.dict(importer, list_dashboards=lambda *_: ("v2", []), request=request):
        create = operations(URL, "token", {TITLE: dashboard}, OWNER, {})
        assert create[0][2] == "POST"
        assert "id" not in create[0][3]

    existing = v2_record(create[0][3]["tags"])
    dashboard["spec"]["display"]["description"] = "Updated"
    with patch.dict(importer, list_dashboards=lambda *_: ("v2", [existing]), request=request):
        update = operations(URL, "token", {TITLE: dashboard}, OWNER, {})
        importer["reconcile_dashboards"]("token", update)
    request.assert_called_once_with(
        f"{URL}/api/v2/dashboards/{DASHBOARD_ID}",
        method="PUT",
        token="token",
        payload=update[0][3],
    )
    assert update[0][3]["name"] == existing["name"]
    assert "generateName" not in update[0][3]


@pytest.mark.parametrize("version", ["v1", "v2"])
def test_explicit_adoption_preflights_title_id_and_ownership(importer, version):
    dashboard = {"version": "v5", "title": TITLE}
    bare = {"id": DASHBOARD_ID, "data": {"title": TITLE}}
    if version == "v2":
        dashboard = {"schemaVersion": "v6", "spec": {"display": {"name": TITLE}}}
        bare = v2_record([])
    operations = importer["dashboard_operations"]
    with patch.dict(importer, list_dashboards=lambda *_: (version, [bare])):
        with pytest.raises(ValueError, match="Unmanaged"):
            operations(URL, "token", {TITLE: dashboard}, OWNER, {})
        with pytest.raises(ValueError, match="does not match"):
            operations(URL, "token", {TITLE: dashboard}, OWNER, {TITLE: "wrong-id"})
        update = operations(URL, "token", {TITLE: dashboard}, OWNER, {TITLE: DASHBOARD_ID})
        assert update[0][1:3] == (f"{URL}/api/{version}/dashboards/{DASHBOARD_ID}", "PUT")
        if version == "v1":
            bare["data"]["tags"] = update[0][3]["tags"]
        else:
            bare["tags"] = update[0][3]["tags"]
        assert operations(URL, "token", {TITLE: dashboard}, OWNER, {})[0][2] == "PUT"
        with pytest.raises(ValueError, match="Unmanaged"):
            operations(URL, "token", {TITLE: dashboard}, "other/dashboards", {TITLE: DASHBOARD_ID})
    with patch.dict(importer, list_dashboards=lambda *_: (version, [bare, bare])):
        with pytest.raises(ValueError, match="Ambiguous"):
            operations(URL, "token", {TITLE: dashboard}, OWNER, {TITLE: DASHBOARD_ID})


def test_v2_retries_unchanged_legacy_export_without_recreating(importer):
    legacy = {"version": "v5", "title": TITLE, "tags": ["env:test"]}
    operations = importer["dashboard_operations"]
    with patch.dict(importer, list_dashboards=lambda *_: ("v2", [])):
        create = operations(URL, "token", {TITLE: legacy}, OWNER, {})
    tags = [dict(zip(("key", "value"), tag.split(":", 1))) for tag in create[0][3]["tags"]]
    with patch.dict(importer, list_dashboards=lambda *_: ("v2", [v2_record(tags)])):
        assert operations(URL, "token", {TITLE: legacy}, OWNER, {}) == []
        with pytest.raises(ValueError, match="requires a V2/v6 export"):
            operations(URL, "token", {TITLE: dict(legacy, description="changed")}, OWNER, {})


def test_adoption_input_validates_uuid(importer, monkeypatch):
    dashboard = {TITLE: {}}
    monkeypatch.setenv("SIGNOZ_DASHBOARD_ADOPT", json.dumps({TITLE: DASHBOARD_ID.upper()}))
    assert importer["dashboard_adoptions"](dashboard) == {TITLE: DASHBOARD_ID}
    monkeypatch.setenv("SIGNOZ_DASHBOARD_ADOPT", json.dumps({"Other title": DASHBOARD_ID}))
    with pytest.raises(ValueError, match="not supplied"):
        importer["dashboard_adoptions"](dashboard)
