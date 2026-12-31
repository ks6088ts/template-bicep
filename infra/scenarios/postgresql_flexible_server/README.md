---
title: PostgreSQL Flexible Server Scenario
description: A Bicep scenario that provisions an Azure Database for PostgreSQL Flexible Server with Entra ID-only authentication, optional pgvector extension, and optional Azure Monitor observability
ms.date: 2026-05-13
---

# PostgreSQL Flexible Server Scenario

A Bicep scenario that provisions an Azure Database for PostgreSQL Flexible Server (`Microsoft.DBforPostgreSQL/flexibleServers`) with Microsoft Entra ID-only authentication (password authentication disabled), an optional pgvector extension for vector similarity search, configurable firewall rules, initial databases, and optionally Azure Monitor-based observability (Log Analytics workspace and diagnostic settings).

By default this scenario provisions a managed environment equivalent to the [`pgvector/pgvector:pg18`](https://hub.docker.com/r/pgvector/pgvector) Docker image: PostgreSQL major version `18` with the `pgvector` extension allow-listed (`azure.extensions = VECTOR`) so it can be enabled with `CREATE EXTENSION vector;` against any database created on the server.

## Overview

This scenario targets the subscription scope and composes reusable modules:

1. [`resource_group` module](../../modules/resource_group/main.bicep) — creates the resource group.
2. [`postgresql_flexible_server` module](../../modules/postgresql_flexible_server/main.bicep) — creates the Azure Database for PostgreSQL Flexible Server, Entra ID administrator, firewall rules, databases, and optional pgvector configuration.
3. [`log_analytics_workspace` module](../../modules/log_analytics_workspace/main.bicep) — creates a Log Analytics workspace when observability is enabled.
4. [`diagnostic_settings` module](../../modules/diagnostic_settings/main.bicep) — routes PostgreSQL server logs and metrics to Log Analytics when observability is enabled.

The scenario layer is responsible for:

* Deriving resource names from a single `name` parameter.
* Composing inputs (default tags, firewall rules, initial databases).
* Forwarding the `entraAdministrator` object to the module unchanged.
* Optionally deploying Azure Monitor based observability when `enableObservability` is `true`.
* Surfacing module outputs to deployment consumers.

## Parameters

<!-- BEGIN GENERATED: parameters -->
| Parameter | Type | Default | Description |
| --- | --- | --- | --- |
| `name` | `string` | _(required)_ | The name of the scenario, used to derive resource names. |
| `location` | `string` | _(required)_ | The location for the resource group and PostgreSQL Flexible Server resources. |
| `tags` | `object` | `{ scenario: name, managedBy: 'bicep' }` | Tags applied to all resources. |
| `entraAdministrator` | `entraAdministratorSpec?` | _(optional)_ | Microsoft Entra ID administrator for the PostgreSQL Flexible Server. When omitted, the principal executing the deployment (returned by deployer()) is registered as the administrator so the scenario can be deployed without any manual edits. Fields: `objectId`, `principalName`, `principalType`, `tenantId`. |
| `version` | `string` | `'18'` | PostgreSQL major version. Defaults to 18 to match the pgvector/pgvector:pg18 reference image. |
| `skuName` | `string` | `'Standard_B1ms'` | The compute SKU name for the flexible server. |
| `skuTier` | `string` | `'Burstable'` | The SKU tier for the flexible server. Allowed: `'Burstable'`, `'GeneralPurpose'`, `'MemoryOptimized'`. |
| `storageSizeGB` | `int` | `32` | Storage size in GB for the flexible server. |
| `enablePgvector` | `bool` | `true` | When true, enables the pgvector extension by setting azure.extensions configuration to VECTOR. |
| `firewallRules` | `firewallRuleSpec[]` | `[{ name: 'AllowAllAzureServices', startIpAddress: '0.0.0.0', endIpAddress: '0.0.0.0' }]` | Firewall rules to create on the flexible server. Defaults to an "Allow Azure services" rule (0.0.0.0/0.0.0.0). Fields: `name`, `startIpAddress`, `endIpAddress`. |
| `databases` | `databaseSpec[]` | `[{ name: 'appdb' }]` | Databases to create on the flexible server. Defaults to a single "appdb" database for validation. Fields: `name`, `charset?`, `collation?`. |
| `enableObservability` | `bool` | `false` | Enable Azure Monitor based observability resources (Log Analytics workspace and diagnostic settings). |
<!-- END GENERATED: parameters -->

## Outputs

<!-- BEGIN GENERATED: outputs -->
| Output | Type | Description |
| --- | --- | --- |
| `resourceGroupId` | `string` | The resource ID of the created resource group. |
| `resourceGroupName` | `string` | The name of the created resource group. |
| `resourceGroupLocation` | `string` | The location of the created resource group. |
| `postgresServerId` | `string` | The resource ID of the created PostgreSQL Flexible Server. |
| `postgresServerName` | `string` | The name of the created PostgreSQL Flexible Server. |
| `postgresServerFqdn` | `string` | The fully qualified domain name (FQDN) of the created PostgreSQL Flexible Server; use this as the connection host. |
| `databaseNames` | `array` | The names of databases created on the flexible server. |
| `logAnalyticsWorkspaceId` | `string` | The resource ID of the created Log Analytics workspace (empty when observability is disabled). |
<!-- END GENERATED: outputs -->

## Usage

The bundled `main.bicepparam` is ready to deploy as-is: by default the scenario registers the principal executing the deployment (obtained via the Bicep [`deployer()`](https://learn.microsoft.com/azure/azure-resource-manager/bicep/bicep-functions-deployment#deployer) function) as the Microsoft Entra administrator, so no manual edits are required.

Deploy with the bundled `bicepparam` file:

```bash
az deployment sub create \
  --location japaneast \
  --template-file main.bicep \
  --parameters main.bicepparam
```

Or with the repository `Makefile`:

```bash
make deploy SCENARIO=postgresql_flexible_server
```

To register a different administrator (for example a security group or a service principal), uncomment and edit the `param entraAdministrator = { ... }` block in `main.bicepparam`. To look up the signed-in user's values, run:

```bash
az ad signed-in-user show --query "{objectId:id, principalName:userPrincipalName, tenantId:tenantId}" -o json
```

To enable observability, set `param enableObservability = true` in `main.bicepparam` (already the default in the bundled file). This deploys a Log Analytics workspace and configures diagnostic settings to send all PostgreSQL server logs and metrics to it.

After deployment, enable and use pgvector in the database:

```sql
-- Connect to your database, then run:
CREATE EXTENSION IF NOT EXISTS vector;

-- Create a table with a vector column (example: 1536-dimension embeddings)
CREATE TABLE embeddings (id SERIAL PRIMARY KEY, content TEXT, embedding VECTOR(1536));

-- Insert a vector
INSERT INTO embeddings (content, embedding) VALUES ('hello world', ARRAY[...]::VECTOR(1536));

-- Query nearest neighbors
SELECT id, content, embedding <=> '[...]'::VECTOR AS distance
FROM embeddings
ORDER BY distance LIMIT 5;
```

### Connecting with Entra ID (token-based, no password)

Since password authentication is disabled, clients must obtain a token for `https://ossrdbms-aad.database.windows.net/.default`:

```bash
# Get an access token for psql
TOKEN=$(az account get-access-token --resource "https://ossrdbms-aad.database.windows.net" --query accessToken -o tsv)

# Connect (replace <fqdn> and <principalName> with your values)
PGPASSWORD="$TOKEN" psql "host=<fqdn> user=<principalName> dbname=appdb sslmode=require"
```

Python example using `psycopg` and `azure-identity`:

```python
from azure.identity import DefaultAzureCredential
import psycopg

cred = DefaultAzureCredential()
token = cred.get_token("https://ossrdbms-aad.database.windows.net/.default").token

conn = psycopg.connect(
    host="<postgresServerFqdn>",
    user="<entraAdministrator.principalName>",
    dbname="appdb",
    password=token,
    sslmode="require",
)

with conn.cursor() as cur:
    cur.execute("SELECT version();")
    print(cur.fetchone())
```

## Architecture

<!-- BEGIN GENERATED: architecture -->
```text
infra/
├── modules/
│   ├── diagnostic_settings/main.bicep
│   ├── log_analytics_workspace/main.bicep
│   ├── naming/main.bicep
│   ├── postgresql_flexible_server/main.bicep
│   └── resource_group/main.bicep
└── scenarios/
    └── postgresql_flexible_server/
        ├── main.bicep
        ├── main.bicepparam
        ├── main.json
        └── README.md
```
<!-- END GENERATED: architecture -->

The scenario targets `subscription` scope, creates the resource group, then provisions the PostgreSQL Flexible Server with Entra ID-only authentication. When `enableObservability = true`, it additionally creates a Log Analytics workspace and routes all server logs and metrics to it via diagnostic settings.

The `postgresql_flexible_server` module handles all child resources inline:

| Child resource | Purpose |
| --- | --- |
| `flexibleServers/administrators` | Registers the Entra ID principal as server administrator |
| `flexibleServers/firewallRules` | Creates 0-N firewall rules from the `firewallRules` array |
| `flexibleServers/databases` | Creates 0-N databases from the `databases` array |
| `flexibleServers/configurations` | Sets `azure.extensions = VECTOR` when `enablePgvector = true` |
