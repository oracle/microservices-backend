"""Contract tests for the repository's OBaaS Helm charts."""

import os
import shutil
import subprocess
from pathlib import Path

import pytest
import yaml

REPOSITORY_ROOT = Path(__file__).resolve().parents[2]
CHART_DIR = REPOSITORY_ROOT / "helm" / "infra-charts" / "obaas"
PREREQS_CHART_DIR = REPOSITORY_ROOT / "helm" / "infra-charts" / "obaas-prereqs"
OPERATOR_ARCHIVE = PREREQS_CHART_DIR / "charts" / "oracle-database-operator-0.3.0.tgz"

helm_bin = shutil.which("helm")
pytestmark = pytest.mark.skipif(helm_bin is None, reason="helm binary not available on PATH")


def _render(*sets: str, upgrade: bool = False) -> subprocess.CompletedProcess[str]:
    command = [
        "helm",
        "template",
        "contract",
        str(CHART_DIR),
        "--namespace",
        "contract",
        "--kube-version",
        os.environ.get("HELM_KUBE_VERSION", "1.36.0"),
        "--set",
        "global.api.apiKey=contract-api-key",
    ]
    if upgrade:
        command.append("--is-upgrade")
    for value in sets:
        command.extend(["--set", value])
    return subprocess.run(command, capture_output=True, text=True, check=False)


def _docs(rendered: str) -> list[dict]:
    return [document for document in yaml.safe_load_all(rendered) if isinstance(document, dict)]


def _resource_names(rendered: str, kind: str) -> set[str]:
    return {
        document["metadata"]["name"]
        for document in _docs(rendered)
        if document.get("kind") == kind and document.get("metadata", {}).get("name")
    }


def test_default_chart_renders_core_resources():
    result = _render()

    assert result.returncode == 0, result.stderr[:500]
    assert {"contract-admin-server", "contract-config-server", "contract-obaas-sidb"}.issubset(
        _resource_names(result.stdout, "Service")
    )
    assert "contract-eureka" in _resource_names(result.stdout, "StatefulSet")
    assert "contract-signoz-custom-import" not in _resource_names(result.stdout, "Job")


def test_envoy_gateway_accepts_the_shared_private_registry_secret():
    result = _render("global.imagePullSecrets[0]=registry-secret")
    assert result.returncode == 0, result.stderr
    resources = {(item["kind"], item["metadata"]["name"]): item for item in _docs(result.stdout)}
    expected = [{"name": "registry-secret"}]

    for kind, name in (
        ("Deployment", "envoy-gateway"),
        ("Deployment", "contract-apisix"),
        ("Job", "contract-gateway-helm-certgen"),
    ):
        assert resources[kind, name]["spec"]["template"]["spec"]["imagePullSecrets"] == expected

    config = yaml.safe_load(resources["ConfigMap", "envoy-gateway-config"]["data"]["envoy-gateway.yaml"])
    proxy = config["envoyProxy"]["provider"]["kubernetes"]["envoyDeployment"]
    ratelimit = config["provider"]["kubernetes"]["rateLimitDeployment"]
    assert proxy["pod"]["imagePullSecrets"] == expected
    assert ratelimit["pod"]["imagePullSecrets"] == expected


@pytest.mark.parametrize(
    ("settings", "service_name", "service_port"),
    [
        ((), "contract-apisix-gateway", 80),
        (
            ("apisix.fullnameOverride=custom-apisix", "apisix.service.http.servicePort=8081"),
            "custom-apisix-gateway",
            8081,
        ),
    ],
)
def test_envoy_route_uses_the_apisix_gateway_service(settings, service_name, service_port):
    result = _render(*settings)
    assert result.returncode == 0, result.stderr
    resources = {(item["kind"], item["metadata"]["name"]): item for item in _docs(result.stdout)}

    service = resources["Service", service_name]
    route = resources["HTTPRoute", "contract-envoy-apisix-all-hosts"]
    gateway = resources["Gateway", "contract-envoy-apisix"]
    assert service["spec"]["ports"][0]["port"] == service_port
    assert route["spec"]["rules"][0]["backendRefs"] == [
        {"name": service_name, "port": service_port}
    ]
    assert gateway["spec"]["listeners"][0]["port"] == 80


def test_fresh_signoz_uses_published_app_and_collector_with_keeper():
    result = _render()
    assert result.returncode == 0, result.stderr
    resources = {(item["kind"], item["metadata"]["name"]): item for item in _docs(result.stdout)}
    signoz = resources["StatefulSet", "contract-signoz"]["spec"]["template"]["spec"]
    assert signoz["containers"][0]["image"] == "docker.io/signoz/signoz:v0.153.0"
    collector = resources["Deployment", "contract-signoz-otel-collector"]["spec"]["template"]["spec"]
    assert collector["containers"][0]["image"] == "docker.io/signoz/signoz-otel-collector:v0.166.0"
    assert ("ClickHouseKeeperInstallation", "contract-keeper") in resources
    assert ("StatefulSet", "contract-zookeeper") not in resources
    assert ("Job", "contract-clickhouse-operator-crd-install") not in resources


def test_custom_signoz_import_uses_parent_settings_after_setup():
    result = _render(
        "signoz-dashboards.enabled=true",
        "signoz-dashboards.dashboards.overview.version=v5",
        "signoz-dashboards.dashboards.overview.title=Application Overview",
        "signoz-dashboards.alerts.restarts.alert=Container Restarts",
        "signoz.auth.existingSecret=custom-signoz-auth",
        "signoz.fullnameOverride=custom-signoz",
        "signoz.signoz.service.port=18080",
    )
    assert result.returncode == 0, result.stderr[:500]

    jobs = {item["metadata"]["name"]: item for item in _docs(result.stdout) if item["kind"] == "Job"}
    setup = jobs["contract-signoz-setup"]
    importer = jobs["contract-signoz-custom-import"]
    assert importer["apiVersion"] == "batch/v1"
    annotation = "helm.sh/hook-weight"
    assert int(importer["metadata"]["annotations"][annotation]) > int(setup["metadata"]["annotations"][annotation])
    pod_spec = importer["spec"]["template"]["spec"]
    env = {var["name"]: var["value"] for var in pod_spec["containers"][0]["env"]}
    assert env["SIGNOZ_URL"] == "http://custom-signoz:18080"
    volumes = {volume["name"]: volume for volume in pod_spec["volumes"]}
    assert volumes["signoz-authn"]["secret"]["secretName"] == "custom-signoz-auth"
    for kind, expected in (("dashboards", "overview.json"), ("alerts", "restarts.json")):
        sources = volumes[kind]["projected"]["sources"]
        assert [item["path"] for source in sources for item in source["configMap"]["items"]] == [expected]


def test_custom_signoz_import_requires_signoz():
    result = _render(
        "signoz.enabled=false",
        "signoz-dashboards.enabled=true",
        "signoz-dashboards.dashboards.overview.title=Application Overview",
    )
    assert result.returncode != 0
    assert "signoz-dashboards.enabled requires signoz.enabled" in result.stderr


def test_invalid_database_type_is_rejected():
    result = _render("database.type=invalid")

    assert result.returncode != 0
    assert "database.type must be one of" in result.stderr


def test_invalid_signoz_upgrade_stage_is_rejected():
    result = _render("signozUpgrade.stage=invalid")

    assert result.returncode != 0
    assert "/signozUpgrade/stage" in result.stderr


def test_other_database_requires_application_or_privileged_secret():
    missing_credentials = _render("database.type=OTHER", "database.other.dsn=db.example:1521/service")

    assert missing_credentials.returncode != 0
    assert "authN.secretName is REQUIRED when privAuthN.secretName is not specified" in missing_credentials.stderr

    preprovisioned_user = _render(
        "database.type=OTHER",
        "database.other.dsn=db.example:1521/service",
        "database.authN.secretName=application-db-authn",
    )

    assert preprovisioned_user.returncode == 0, preprovisioned_user.stderr
    assert not any(
        name.startswith("contract-obaas-run-sql")
        for name in _resource_names(preprovisioned_user.stdout, "Job")
    )
    assert "contract-obaas-db-init" not in _resource_names(preprovisioned_user.stdout, "ConfigMap")


def test_oci_existing_config_cannot_mix_inline_values():
    result = _render(
        "database.oci_config.configMapName=oci-config",
        "database.oci_config.tenancy=ocid1.tenancy.test",
    )

    assert result.returncode != 0
    assert "cannot also provide tenancy" in result.stderr


# TODO: stale test for the removed two-stage SigNoz upgrade workflow (superseded
# by the destructive-replace design in aa5ddd7f). Commented out rather than deleted
# pending decision on related cleanup.
# def test_signoz_stage1_upgrade_hooks_render_only_for_upgrade():
#     install = _render("signozUpgrade.stage=stage1", "signoz.enabled=true")
#     upgrade = _render("signozUpgrade.stage=stage1", "signoz.enabled=true", upgrade=True)
#
#     assert install.returncode == 0, install.stderr[:500]
#     assert upgrade.returncode == 0, upgrade.stderr[:500]
#     assert "helm.sh/hook: post-upgrade" not in install.stdout
#     assert "helm.sh/hook: post-upgrade" in upgrade.stdout


def test_operator_dependency_archive_is_locked_to_release_2_3_0():
    assert OPERATOR_ARCHIVE.is_file()
    result = subprocess.run(
        ["helm", "show", "chart", str(OPERATOR_ARCHIVE)],
        capture_output=True,
        text=True,
        check=False,
    )

    assert result.returncode == 0, result.stderr
    metadata = yaml.safe_load(result.stdout)
    assert metadata["version"] == "0.3.0"
    assert metadata["appVersion"] == "2.3.0"


def test_prereqs_renders_oracle_database_operator_2_3_0():
    result = subprocess.run(
        [
            "helm", "template", "contract", str(PREREQS_CHART_DIR),
            "--namespace", "contract", "--include-crds",
            "--kube-version", os.environ.get("HELM_KUBE_VERSION", "1.36.0"),
            "--set", "oracle-database-operator.scope.mode=namespace",
            "--set", "oracle-database-operator.scope.watchNamespaces[0]=tenant1",
        ],
        capture_output=True,
        text=True,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    documents = _docs(result.stdout)
    resources = {(doc["kind"], doc["metadata"]["name"]): doc for doc in documents}
    deployment = resources["Deployment", "oracle-database-operator-controller-manager"]
    manager = deployment["spec"]["template"]["spec"]["containers"][0]
    assert manager["image"] == "container-registry.oracle.com/database/operator:2.3.0"

    agent_factory = "agentfactories.privateai.oracle.com"
    connection_manager = "connectionmanagers.network.oracle.com"
    observer = resources["CustomResourceDefinition", "databaseobservers.observability.oracle.com"]
    assert [version["name"] for version in observer["spec"]["versions"]] == ["v4"]
    assert ("CustomResourceDefinition", agent_factory) in resources
    assert ("CustomResourceDefinition", connection_manager) in resources

    hook = resources["Job", "oracle-database-operator-crd-configuration"]
    hook_args = hook["spec"]["template"]["spec"]["initContainers"][0]["args"]
    assert {f"customresourcedefinition/{name}" for name in (agent_factory, connection_manager)} <= set(hook_args)

    for kind in ("MutatingWebhookConfiguration", "ValidatingWebhookConfiguration"):
        webhooks = [
            rule
            for doc in documents
            if doc["kind"] == kind and doc["metadata"]["name"].startswith("oracle-database-operator-")
            for webhook in doc["webhooks"]
            for rule in webhook["rules"]
        ]
        assert any(rule["resources"] == ["connectionmanagers"] and rule["apiVersions"] == ["v4"] for rule in webhooks)
        assert {version for rule in webhooks if "databaseobservers" in rule["resources"]
                for version in rule["apiVersions"]} == {"v4"}

    manager_rules = next(
        doc["rules"] for doc in documents
        if doc["kind"] == "ClusterRole"
        and doc["metadata"]["name"].startswith("oracle-database-operator-")
        and doc["metadata"]["name"].endswith("-manager-role")
    )
    for group, resource, verb in (
        ("privateai.oracle.com", "agentfactories/status", "patch"),
        ("network.oracle.com", "connectionmanagers", "watch"),
        ("batch", "jobs", "create"),
    ):
        assert any(group in rule["apiGroups"] and resource in rule["resources"] and verb in rule["verbs"]
                   for rule in manager_rules)
