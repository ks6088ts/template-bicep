---
title: Microsoft Foundry Scenario
description: A Bicep scenario that provisions Azure AI Foundry account, project, model deployments, and optional role assignments for any number of existing User Assigned Managed Identities, service principals, or users
ms.date: 2026-05-11
---

# Microsoft Foundry Scenario

A Bicep scenario that provisions an Azure AI Foundry account (`Microsoft.CognitiveServices/accounts`), a Foundry project, model deployments, and (optionally) scope-limited role assignments for any number of existing User Assigned Managed Identities (UAMI), Microsoft Entra service principals, and Microsoft Entra users. It can also opt in Azure Monitor based observability (Log Analytics, Application Insights, diagnostic settings, and Foundry project tracing connection).

## Overview

This scenario targets the subscription scope and composes reusable modules:

1. [`resource_group` module](../../modules/resource_group/main.bicep) — creates the resource group.
2. [`microsoft_foundry` module](../../modules/microsoft_foundry/main.bicep) — creates the Azure AI Foundry account.
3. [`microsoft_foundry_project` module](../../modules/microsoft_foundry_project/main.bicep) — creates the Foundry project under the account.
4. [`microsoft_foundry_model_deployment` module](../../modules/microsoft_foundry_model_deployment/main.bicep) — creates model deployments under the account.
5. [`role_assignments` module](../../modules/role_assignments/main.bicep) — grants Foundry inference permissions to any combination of existing UAMIs, service principals, and users at account scope (all opt-in via array parameters).
6. [`log_analytics_workspace` module](../../modules/log_analytics_workspace/main.bicep) — creates a Log Analytics workspace when observability is enabled.
7. [`application_insights` module](../../modules/application_insights/main.bicep) — creates workspace-based Application Insights when observability is enabled.
8. [`diagnostic_settings` module](../../modules/diagnostic_settings/main.bicep) — routes Foundry account logs/metrics to Log Analytics when observability is enabled.
9. [`microsoft_foundry_connection` module](../../modules/microsoft_foundry_connection/main.bicep) — registers Application Insights as a Foundry project connection for tracing when observability is enabled.

The scenario layer is responsible for:

* Deriving resource names from a single `name` parameter.
* Composing inputs (default tags, model list, role definition IDs).
* Accepting three independent array parameters — UAMIs, service principal object IDs, and user object IDs — each defaulting to `[]`. **By default, no role assignments are created**, and supplying any non-empty array opts that category in.
* Deploying models sequentially with `@batchSize(1)` to avoid concurrent deployment conflicts.
* Optionally deploying Azure Monitor/Application Insights based observability when `enableObservability` is `true`.
* Surfacing module outputs to deployment consumers.

For every supplied identity, the scenario emits one role assignment per entry in `roleDefinitionIds`. The default `roleDefinitionIds` is **Cognitive Services OpenAI User** (`5e0bd9bd-7b93-4f28-af87-19fc36ad61bd`), the stable minimal permission set for model inference calls against the Foundry account. Each category has a dedicated `principalType` (`'ServicePrincipal'` for UAMIs and service principals, `'User'` for users) — placing an ID under the wrong array will cause Azure RBAC to reject the deployment with `UnmatchedPrincipalType`.

## Parameters

<!-- BEGIN GENERATED: parameters -->
| Parameter | Type | Default | Description |
| --- | --- | --- | --- |
| `name` | `string` | _(required)_ | The name of the scenario, used to derive resource names. |
| `location` | `string` | _(required)_ | The location for the resource group and Azure AI Foundry resources. |
| `tags` | `object` | `{ scenario: name, managedBy: 'bicep' }` | Tags applied to all resources. |
| `existingUserAssignedIdentities` | `uamiReference[]` | `[]` | Optional. Existing User Assigned Managed Identities (UAMI) to grant Azure AI Foundry inference permissions. Leave empty to skip. Fields: `name`, `resourceGroup`. |
| `existingServicePrincipalObjectIds` | `string[]` | `[]` | Optional. Object (principal) IDs of existing Microsoft Entra service principals to grant Azure AI Foundry inference permissions. Use the object ID of the Enterprise Application, not the application (client) ID. Leave empty to skip. |
| `existingUserObjectIds` | `string[]` | `[]` | Optional. Object IDs of existing Microsoft Entra users to grant Azure AI Foundry inference permissions. Leave empty to skip. |
| `disableLocalAuth` | `bool` | `true` | Disable local authentication (API keys) on the Azure AI Foundry account. Set to false to enable API key based authentication. |
| `enableObservability` | `bool` | `false` | Enable Azure Monitor based observability resources (Log Analytics, Application Insights, diagnostic settings, and Foundry project tracing connection). |
| `models` | `modelDeploymentSpec[]` | _(see `main.bicep`)_ | The list of model deployments to create in Azure AI Foundry. Defaults target models broadly available in regions such as japaneast; override via main.bicepparam if the target region/quota differs. Fields: `name`, `modelName`, `modelVersion?`, `modelFormat?`, `skuName?`, `skuCapacity?`, `raiPolicyName?`. |
| `roleDefinitionIds` | `string[]` | `['5e0bd9bd-7b93-4f28-af87-19fc36ad61bd']` | Role definition GUIDs assigned to every existing UAMI, service principal, and user at Azure AI Foundry account scope. Defaults to Cognitive Services OpenAI User. |
<!-- END GENERATED: parameters -->

## Outputs

<!-- BEGIN GENERATED: outputs -->
| Output | Type | Description |
| --- | --- | --- |
| `resourceGroupId` | `string` | The resource ID of the created resource group. |
| `resourceGroupName` | `string` | The name of the created resource group. |
| `resourceGroupLocation` | `string` | The location of the created resource group. |
| `foundryAccountId` | `string` | The resource ID of the created Azure AI Foundry account. |
| `foundryAccountName` | `string` | The name of the created Azure AI Foundry account. |
| `foundryEndpoint` | `string` | The endpoint of the created Azure AI Foundry account. |
| `foundryProjectId` | `string` | The resource ID of the created Azure AI Foundry project. |
| `foundryProjectName` | `string` | The name of the created Azure AI Foundry project. |
| `deployedModelNames` | `array` | The names of model deployments requested by this scenario. |
| `logAnalyticsWorkspaceId` | `string` | The resource ID of the created Log Analytics workspace (empty when observability is disabled). |
| `applicationInsightsId` | `string` | The resource ID of the created Application Insights component (empty when observability is disabled). |
| `applicationInsightsConnectionString` | `string` | The connection string of the created Application Insights component (empty when observability is disabled). |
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
make deploy SCENARIO=microsoft_foundry
```

If target region does not support one of the default models (`gpt-5.4-mini`, `gpt-5`, `text-embedding-3-large`, `text-embedding-3-small`), edit `main.bicepparam` and remove/replace unsupported entries in `models` to match what is available in your region/quota. Check availability with `az cognitiveservices model list --location <region>`.

The `microsoft_foundry` module defaults `disableLocalAuth` to `true` (API keys disabled, Entra ID only). The bundled `main.bicepparam` overrides this with `param disableLocalAuth = false`, so deploying with the bundled parameter file enables API key based authentication on the Foundry account. Set `param disableLocalAuth = true` in `main.bicepparam` (or remove the line to fall back to the module default) to require Entra ID authentication only.

To enable observability, set `param enableObservability = true` in `main.bicepparam`. This deploys Log Analytics + workspace-based Application Insights, sends Foundry account platform logs/metrics through Diagnostic Settings, and registers the App Insights connection under the Foundry project. After deployment, open Azure AI Foundry portal -> your project -> **Tracing** and confirm Application Insights appears as connected.

```python
from azure.identity import DefaultAzureCredential
from openai import AzureOpenAI

client = AzureOpenAI(
    azure_endpoint="https://<foundry-account-name>.cognitiveservices.azure.com/",
    azure_ad_token_provider=DefaultAzureCredential(),
    api_version="2024-10-21"
)

response = client.chat.completions.create(
    model="gpt-5.4-mini",
    messages=[{"role": "user", "content": "Hello from UAMI"}]
)
print(response.choices[0].message.content)
```

## Architecture

<!-- BEGIN GENERATED: architecture -->
```text
infra/
├── modules/
│   ├── application_insights/main.bicep
│   ├── diagnostic_settings/main.bicep
│   ├── log_analytics_workspace/main.bicep
│   ├── microsoft_foundry/main.bicep
│   ├── microsoft_foundry_connection/main.bicep
│   ├── microsoft_foundry_model_deployment/main.bicep
│   ├── microsoft_foundry_project/main.bicep
│   ├── naming/main.bicep
│   ├── resource_group/main.bicep
│   ├── role_assignment/main.bicep
│   └── role_assignments/main.bicep
└── scenarios/
    └── microsoft_foundry/
        ├── main.bicep
        ├── main.bicepparam
        ├── main.json
        └── README.md
```
<!-- END GENERATED: architecture -->

The scenario targets `subscription` scope, creates the resource group and Foundry resources, and deploys models sequentially. When any of the three identity arrays is non-empty, it also grants inference permissions on the Foundry account to those identities; one role assignment is emitted per (identity, roleDefinitionId) pair. When `enableObservability = true`, it additionally creates Log Analytics/Application Insights, routes Foundry account diagnostics to Log Analytics, and registers Application Insights as a Foundry project connection for tracing.

### Looking up principal object IDs

Each optional identity array expects IDs whose actual Microsoft Entra type matches the hardcoded `principalType` for that category. Placing an ID under the wrong category results in a deployment-time `UnmatchedPrincipalType` error from Azure RBAC.

| Parameter | Expected Entra type | Retrieval example |
| --- | --- | --- |
| `existingServicePrincipalObjectIds` | `ServicePrincipal` (Enterprise Application object ID, not application/client ID) | `az ad sp show --id <application-id-or-name> --query id --output tsv` |
| `existingUserObjectIds` | `User` | `az ad signed-in-user show --query id --output tsv` or `az ad user show --id <upn-or-objectid> --query id --output tsv` |
| `existingUserAssignedIdentities` | `ServicePrincipal` (managed identity) | `az identity show --name <uami-name> --resource-group <rg-name>` |
