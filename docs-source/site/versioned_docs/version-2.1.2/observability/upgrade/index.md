---
title: SigNoz upgrade
sidebar_position: 9
---

# SigNoz upgrade

For an existing OBaaS release with bundled SigNoz, choose whether to replace the
observability stack or preserve its data before upgrading the application.

## Replace bundled SigNoz and discard observability data

Use this procedure only when you can discard existing observability data.
The pre-upgrade hook deletes the release's bundled ClickHouse installation,
SigNoz and ZooKeeper StatefulSets, and their matching persistent volume claims.

1. Follow the [OBaaS upgrade guide](../../upgrade/index.mdx) through the
   prerequisite and Envoy Gateway CRD updates.
2. From the repository root, upgrade the existing application release with
   both destructive replacement settings.

```bash
helm upgrade <app-release> helm/infra-charts/obaas \
  -n <application-namespace> \
  -f <customer-values-file> \
  --set signozUpgrade.mode=destructive-replace \
  --set signozUpgrade.confirmDataLoss=true \
  --wait --timeout 30m
```

## Preserve observability data

Keep the existing deployment in place while you plan and validate the
migration. Back up ClickHouse telemetry and the SigNoz metadata database
(SQLite or PostgreSQL, depending on your deployment), and verify that you can
restore both before making changes.

- Use the [SigNoz upgrade path tool and version guides](https://signoz.io/docs/operate/upgrade/)
  to identify the required stops between your deployed and target versions.
- If your path includes upgrading ClickHouse to 25.12.5, follow the
  [SigNoz ClickHouse upgrade and backup steps](https://signoz.io/docs/operate/migration/upgrade-0-131/).
- For the move to Helm chart 1.x, follow the
  [SigNoz data-preserving Helm chart upgrade guide](https://signoz.io/docs/operate/migration/upgrade-0-152/).
  It covers retaining ZooKeeper during the upgrade, changes to values and the
  ClickHouse operator, and backing up bundled PostgreSQL.

The upstream commands target a standalone `signoz/signoz` release. For
OBaaS-bundled SigNoz, adapt the steps to the existing OBaaS release and its
`signoz` values, and validate the migration against a restored copy before
upgrading the live release.
