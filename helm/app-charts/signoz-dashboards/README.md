# Import SigNoz Dashboards and Alerts

Use this chart to import dashboards, alerts, or both into an existing OBaaS
SigNoz instance.

## 1. Supply dashboards and alerts

### Supply definitions through values

Use the `dashboards` and `alerts` maps to pass definitions without changing the
chart. Each key supplies a filename stem and each value contains the SigNoz
document as a YAML object or a JSON string. Use a SigNoz dashboard export for
each dashboard and follow [`alerts/example.json`](alerts/example.json) for a
native alert rule.

For example, save this as `custom-signoz.yaml` and pass it with
`-f custom-signoz.yaml`:

```yaml
includeBundled: false
dashboards:
  overview:
    version: v5
    title: Custom Overview
    description: Dashboard provisioned through Helm values.
    tags: []
    variables: {}
    layout: []
    panelMap: {}
    widgets: []
```

You can also supply JSON from a file with `--set-file`, pass a JSON object with
`--set-json`, or set individual fields using `--set` and `--set-string`. For
example, add these flags to the install command in step 2:

```bash
--set includeBundled=false \
--set-file dashboards.overview=./overview.json \
--set-file alerts.restarts=./restarts.json
```

To set individual dashboard fields, supply an object through `-f` or `--set-json`
and use a flag such as `--set-string 'dashboards.overview.title=Production Overview'`.

Bundled files are included by default. A runtime definition with the same
filename stem replaces the bundled definition of that type. Set
`includeBundled: false` to import only the definitions supplied as values.

### Bundle JSON files with the chart

**Dashboards**

- Export each dashboard as JSON from SigNoz.
- Copy the files into [`dashboards/`](dashboards/), one dashboard per file.
- Remove `dashboards/sample-application.json` if you do not want the sample.

**Alerts**

- Copy individual alert definitions into [`alerts/`](alerts/), following
  [`alerts/example.json`](alerts/example.json).
- To keep multiple alerts in one file, use a `schemaVersion: 1` inventory with
  an `alerts` array. The [importer](scripts/import-dashboards.py) defines the
  supported inventory settings.
- Remove `alerts/example.json` if you do not want the sample. Otherwise, it is
  imported disabled and uses notification policy routing.

Put `.json` files directly in these directories. Subdirectories are skipped.

With either method, include at least one dashboard or alert and use unique
dashboard titles and alert names. Keep credentials out of definitions. Review
namespace selectors, thresholds, enabled settings, and notification channel
names. Create any referenced channels in SigNoz before importing. To use
notification policies, configure routing in SigNoz and set
`notificationSettings.usePolicy: true` in individual alert definitions.

## 2. Install or update

Run from the repository root:

```bash
helm upgrade --install my-dashboards helm/app-charts/signoz-dashboards \
  --namespace <application-namespace> \
  --set signoz.releaseName=<OBaaS-release-name> \
  --set signoz.auth.existingSecret=signoz-authn \
  --timeout 15m
```

Use the same namespace as OBaaS. Set `signoz.releaseName` to your OBaaS release
name and `signoz.auth.existingSecret` to its existing SigNoz credential Secret,
which must contain `email` and `password`.

For example, with OBaaS release `obaas-tenant1` in namespace `tenant1`:

```bash
helm upgrade --install my-dashboards helm/app-charts/signoz-dashboards \
  --namespace tenant1 \
  --set signoz.releaseName=obaas-tenant1 \
  --set signoz.auth.existingSecret=signoz-authn \
  --timeout 15m
```

After editing your values or bundled JSON files, rerun the command with the same
release name and supply the complete set of definitions you want to import.

## 3. Verify the import

Open SigNoz and confirm your dashboards and alerts appear. Review alert settings
and notification routing before enabling alerts, and test notification delivery.

If installation fails, check the release and import logs:

```bash
helm status my-dashboards -n <application-namespace>
kubectl logs -n <application-namespace> job/my-dashboards-signoz-setup \
  -c signoz-setup
```
