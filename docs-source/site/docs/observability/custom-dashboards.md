---
title: Custom dashboards and alerts
sidebar_position: 5.5
---

Import custom dashboards and alert rules when you install or upgrade OBaaS.
You can also import them into an existing SigNoz instance with a separate Helm
release.

## Prepare your definitions

Export each dashboard as JSON from SigNoz. For native alert rules, use
`helm/app-charts/signoz-dashboards/alerts/example.json` in the OBaaS repository
as a starting point. The importer also accepts a `schemaVersion: 1` inventory
containing an `alerts` array. See the chart's
`scripts/import-dashboards.py` for supported inventory settings.

Use unique dashboard titles and alert names. Review selectors, thresholds,
and enabled settings before importing. Create referenced notification channels
or configure a routing policy and set `notificationSettings.usePolicy: true`
on the rule.

## Import with OBaaS

Save custom definitions under `signoz-dashboards.dashboards` and
`signoz-dashboards.alerts` in a Helm values file. Each map key is a filename
stem. Each value is the complete export or rule as a YAML object or JSON
string. Provide at least one dashboard or alert.

For example, save this as `custom-signoz.yaml`:

```yaml
signoz-dashboards:
  enabled: true
  dashboards:
    overview:
      version: v5
      title: Application Overview
      description: Dashboard provisioned through Helm values.
      tags: []
      variables: {}
      layout: []
      panelMap: {}
      widgets: []
```

Layer the values file after your normal OBaaS values. You can also pass
additional JSON files at install time with `--set-file`:

```bash
helm upgrade --install <app-release> helm/infra-charts/obaas \
  --namespace <application-namespace> \
  -f <obaas-values-file> \
  -f custom-signoz.yaml \
  --set-file 'signoz-dashboards.alerts.restarts=./restarts.json' \
  --timeout 15m
```

Use `--set signoz-dashboards.enabled=true` if you pass all definitions on
the command line. Use `--set-json` to pass a complete JSON object inline or
`--set-string 'signoz-dashboards.dashboards.overview.title=Production Overview'`
to override a field in a dashboard supplied as an object.

OBaaS must have SigNoz enabled. The custom import Job uses the release's SigNoz
Service and credential Secret. It runs after the built-in SigNoz setup Job.
The dependency's sample files are excluded by default.

## Import with a separate Helm release

Use the standalone chart to import definitions independently of an OBaaS
upgrade. Install it in the same namespace as OBaaS. Point it at the platform
release and a SigNoz credential Secret containing `email` and `password`.
Drop the `signoz-dashboards` prefix from the dashboard and alert values for
a standalone install.

For example, run from the repository root:

```bash
helm upgrade --install my-dashboards helm/app-charts/signoz-dashboards \
  --namespace <application-namespace> \
  --set signoz.releaseName=<app-release> \
  --set signoz.auth.existingSecret=signoz-authn \
  --set includeBundled=false \
  --set-file 'dashboards.overview=./overview.json' \
  --set-file 'alerts.restarts=./restarts.json' \
  --timeout 15m
```

The standalone chart can also import JSON files placed directly in its
`dashboards/` and `alerts/` directories. Omit `--set includeBundled=false`
to include those files.

## Verify and update imports

Open SigNoz and confirm the imported dashboards and alerts appear. See
[Access SigNoz](./access.md) for connection instructions. Review alert
settings and test notification routing before enabling alerts.

After changing your definitions, rerun the same Helm command with the complete
set of desired definitions. Imports update dashboards and alerts managed by
that Helm release in place. Dashboard IDs and URLs are preserved.

To adopt an existing dashboard, set `signoz-dashboards.dashboardAdopt` to a map
from its exact title to the SigNoz ID shown in its dashboard URL. Use
`dashboardAdopt` with the standalone chart. Remove the entry after a successful
adoption.

When editing or adopting a dashboard, use the current export format from your
target SigNoz instance. If SigNoz converted an older export when creating a
dashboard, the importer skips repeat imports of that definition while it remains
unchanged.

Removing a definition or uninstalling the release leaves the imported item
in SigNoz. Delete unwanted items in SigNoz.

If an import fails, check the Helm release and the Job logs. For an import
through OBaaS:

```bash
helm status <app-release> -n <application-namespace>
kubectl logs -n <application-namespace> job/<app-release>-signoz-custom-import
```

For a separate Helm release, use its release name and the
`<release-name>-signoz-setup` Job.
