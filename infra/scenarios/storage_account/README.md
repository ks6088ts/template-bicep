---
title: Storage Account Scenario
description: A Bicep scenario that provisions a general-purpose Azure Storage Account with Entra ID-only authentication, pre-created containers/queues/tables/shares, and optional Azure Monitor observability
ms.date: 2026-05-16
---

# Storage Account Scenario

A Bicep scenario that provisions an Azure Storage Account (`Microsoft.Storage/storageAccounts`) with Microsoft Entra ID-first security defaults (Shared Key disabled by default), optional pre-created Blob containers / Queues / Tables / File shares, and optional Azure Monitor-based observability (Log Analytics workspace and diagnostic settings for the blob/queue/table/file sub-services).

## Overview

This scenario targets the subscription scope and composes reusable modules:

1. [`resource_group` module](../../modules/resource_group/main.bicep) — creates the resource group.
2. [`storage_account` module](../../modules/storage_account/main.bicep) — creates the Storage Account, configures Entra ID-first defaults, and optionally creates containers/queues/tables/shares.
3. [`log_analytics_workspace` module](../../modules/log_analytics_workspace/main.bicep) — creates a Log Analytics workspace when observability is enabled.
4. [`diagnostic_settings` module](../../modules/diagnostic_settings/main.bicep) — routes Storage sub-service diagnostics (blob/queue/table/file) to Log Analytics when observability is enabled.
5. [`role_assignments` module](../../modules/role_assignments/main.bicep) — grants Storage data roles at Storage Account scope when principal arrays are provided.

The scenario layer is responsible for:

* Deriving resource names from a single `name` parameter.
* Forwarding storage configuration parameters to the reusable module.
* Optionally deploying Azure Monitor based observability when `enableObservability` is `true`.
* Optionally granting RBAC roles when identity/principal arrays are non-empty.
* Surfacing module outputs to deployment consumers.

## Parameters

<!-- BEGIN GENERATED: parameters -->
| Parameter | Type | Default | Description |
| --- | --- | --- | --- |
| `name` | `string` | _(required)_ | The name of the scenario, used to derive resource names. |
| `location` | `string` | _(required)_ | The location for the resource group and Storage Account resources. |
| `tags` | `object` | `{ scenario: name, managedBy: 'bicep' }` | Tags applied to all resources. |
| `skuName` | `string` | `'Standard_LRS'` | The SKU name for the Storage Account. Allowed: `'Standard_LRS'`, `'Standard_GRS'`, `'Standard_RAGRS'`, `'Standard_ZRS'`, `'Standard_GZRS'`, `'Standard_RAGZRS'`, `'Premium_LRS'`. |
| `kind` | `string` | `'StorageV2'` | The kind for the Storage Account. Allowed: `'StorageV2'`, `'BlockBlobStorage'`, `'FileStorage'`. |
| `accessTier` | `string` | `'Hot'` | The access tier for the Storage Account (StorageV2 only). Allowed: `'Hot'`, `'Cool'`. |
| `enableHierarchicalNamespace` | `bool` | `false` | When true, enables hierarchical namespace (Data Lake Storage Gen2). StorageV2 only. |
| `publicNetworkAccess` | `string` | `'Enabled'` | Public network access setting. Allowed: `'Enabled'`, `'Disabled'`. |
| `allowSharedKeyAccess` | `bool` | `false` | When true, allows Shared Key (account key / SAS) authorization. Defaults to false for Entra ID-only access. |
| `blobContainers` | `blobContainerSpec[]` | `[{ name: 'default' }]` | Blob containers to create. Fields: `name`, `publicAccess?`. |
| `queues` | `queueSpec[]` | `[{ name: 'default' }]` | Queues to create. Fields: `name`, `metadata?`. |
| `tables` | `tableSpec[]` | `[{ name: 'default' }]` | Tables to create. Fields: `name`. |
| `fileShares` | `fileShareSpec[]` | `[{ name: 'default' }]` | File shares to create. Fields: `name`, `shareQuota?`, `accessTier?`. |
| `existingUserAssignedIdentities` | `uamiReference[]` | `[]` | Optional. Existing User Assigned Managed Identities (UAMI) to grant storage data permissions. Leave empty to skip. Fields: `name`, `resourceGroup`. |
| `existingServicePrincipalObjectIds` | `string[]` | `[]` | Optional. Object (principal) IDs of existing Microsoft Entra service principals to grant storage data permissions. Use the object ID of the Enterprise Application, not the application (client) ID. Leave empty to skip. |
| `existingUserObjectIds` | `string[]` | `[]` | Optional. Object IDs of existing Microsoft Entra users to grant storage data permissions. Leave empty to skip. |
| `roleDefinitionIds` | `string[]` | _(see `main.bicep`)_ | Role definition GUIDs assigned to every existing UAMI, service principal, and user at Storage Account scope. Defaults to the Storage Blob / Queue / Table Data Contributor and Storage File Data Privileged Contributor roles. |
| `enableObservability` | `bool` | `false` | Enable Azure Monitor based observability resources (Log Analytics workspace and diagnostic settings). |
<!-- END GENERATED: parameters -->

## Outputs

<!-- BEGIN GENERATED: outputs -->
| Output | Type | Description |
| --- | --- | --- |
| `resourceGroupId` | `string` | The resource ID of the created resource group. |
| `resourceGroupName` | `string` | The name of the created resource group. |
| `resourceGroupLocation` | `string` | The location of the created resource group. |
| `storageAccountId` | `string` | The resource ID of the created Storage Account. |
| `storageAccountName` | `string` | The name of the created Storage Account. |
| `blobEndpoint` | `string` | The blob endpoint of the created Storage Account. |
| `queueEndpoint` | `string` | The queue endpoint of the created Storage Account. |
| `tableEndpoint` | `string` | The table endpoint of the created Storage Account. |
| `fileEndpoint` | `string` | The file endpoint of the created Storage Account. |
| `dfsEndpoint` | `string` | The dfs endpoint of the created Storage Account (meaningful when `enableHierarchicalNamespace` is true). |
| `blobContainerNames` | `array` | The names of blob containers created. |
| `queueNames` | `array` | The names of queues created. |
| `tableNames` | `array` | The names of tables created. |
| `fileShareNames` | `array` | The names of file shares created. |
| `logAnalyticsWorkspaceId` | `string` | The resource ID of the created Log Analytics workspace (empty when observability is disabled). |
| `uamiRoleAssignmentIds` | `string[]` | Resource IDs of role assignments granted to existing UAMIs, one per (UAMI, role) pair (empty when no UAMI is attached). |
| `principalRoleAssignmentIds` | `string[]` | Resource IDs of role assignments granted to existing service principals and users, one per (principal, role) pair (empty when none are attached). |
<!-- END GENERATED: outputs -->

## Usage

Deploy with the bundled `bicepparam` file:

```bash
az deployment sub create \
  --location japaneast \
  --template-file main.bicep \
  --parameters main.bicepparam
```

Or with the repository `Makefile`:

```bash
make deploy SCENARIO=storage_account
```

### Important: no RBAC granted by default

This scenario intentionally does **not** grant Storage data roles to the deployment principal by default (the `existing*` arrays default to empty). After deployment, add yourself (or your app identity) to `existingUserAssignedIdentities` / `existingServicePrincipalObjectIds` / `existingUserObjectIds`, or create role assignments out-of-band.

## Architecture

<!-- BEGIN GENERATED: architecture -->
```text
infra/
├── modules/
│   ├── diagnostic_settings/main.bicep
│   ├── log_analytics_workspace/main.bicep
│   ├── naming/main.bicep
│   ├── resource_group/main.bicep
│   ├── role_assignment/main.bicep
│   ├── role_assignments/main.bicep
│   └── storage_account/main.bicep
└── scenarios/
    └── storage_account/
        ├── main.bicep
        ├── main.bicepparam
        ├── main.json
        └── README.md
```
<!-- END GENERATED: architecture -->

The scenario targets `subscription` scope, creates the resource group, then provisions the Storage Account with Entra ID-first defaults. When `enableObservability = true`, it additionally creates a Log Analytics workspace and configures diagnostic settings for the blob/queue/table/file sub-services to route all logs and metrics to Log Analytics.

### Notes on `kind` vs sub-services

The default `kind = 'StorageV2'` supports Blob/Queue/Table/File. If you change `kind`, ensure you also adjust the arrays:

* `kind = 'BlockBlobStorage'`: Blob only (set `queues`, `tables`, `fileShares` to `[]`).
* `kind = 'FileStorage'`: File only (set `blobContainers`, `queues`, `tables` to `[]`).

## Connecting with Entra ID (no Shared Key)

The Storage Account module defaults to `allowSharedKeyAccess = false` and `defaultToOAuthAuthentication = true`. Use Entra ID-based auth flows (managed identity or user login).

### Azure CLI example

```bash
az storage blob upload \
  --account-name <storageAccountName> \
  --container-name default \
  --name hello.txt \
  --file ./hello.txt \
  --auth-mode login
```

### Python examples (Blob + Queue)

Blob:

```python
from azure.identity import DefaultAzureCredential
from azure.storage.blob import BlobServiceClient

credential = DefaultAzureCredential()
client = BlobServiceClient(account_url="https://<storageAccountName>.blob.core.windows.net", credential=credential)

container = client.get_container_client("default")
container.upload_blob("hello.txt", b"hello", overwrite=True)
```

Queue:

```python
from azure.identity import DefaultAzureCredential
from azure.storage.queue import QueueClient

credential = DefaultAzureCredential()
queue = QueueClient(account_url="https://<storageAccountName>.queue.core.windows.net", queue_name="default", credential=credential)

queue.send_message("hello")
```

## RBAC role assignment notes

To grant roles via this scenario, you need the principal object IDs.

| Principal | Lookup | Notes |
| --- | --- | --- |
| Signed-in user | `az ad signed-in-user show --query id -o tsv` | Use this for `existingUserObjectIds`. |
| Service principal | `az ad sp show --id <appId> --query id -o tsv` | Use the app registration's client ID (`appId`) to look up its object ID. |
| Managed identity (UAMI) | `az identity show -g <rg> -n <name> --query principalId -o tsv` | Use this for `existingUserAssignedIdentities`. |

## Re-enabling Shared Key (`allowSharedKeyAccess = true`)

Only enable Shared Key authorization when you fully understand the implications (account keys and SAS tokens are bearer credentials). Prefer Entra ID with managed identities for application access.

