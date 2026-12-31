---
title: User Assigned Managed Identity Scenario
description: A Bicep scenario that provisions multiple User Assigned Managed Identities inside a dedicated resource group via reusable modules
ms.date: 2026-05-14
---

# User Assigned Managed Identity Scenario

A Bicep scenario that provisions one or more User Assigned Managed Identities (UAMIs) inside a dedicated resource group. It demonstrates the recommended layout for scenarios that compose multiple reusable modules under `infra/modules/`.

## Overview

This scenario targets the subscription scope and composes two reusable modules:

1. [`resource_group` module](../../modules/resource_group/main.bicep) — creates the resource group.
2. [`user_assigned_managed_identity` module](../../modules/user_assigned_managed_identity/main.bicep) — creates each UAMI inside that resource group (called once per entry in `userAssignedIdentities`).

The scenario layer is responsible for:

* Deriving the resource group name from a single `name` parameter.
* Composing inputs (UAMI names, default tags).
* Calling the modules with explicit parameters and correct dependency ordering.
* Surfacing the module outputs to deployment consumers.

## Parameters

<!-- BEGIN GENERATED: parameters -->
| Parameter | Type | Default | Description |
| --- | --- | --- | --- |
| `name` | `string` | _(required)_ | The name of the scenario, used to derive resource names. |
| `location` | `string` | _(required)_ | The location for the resource group and User Assigned Managed Identities. |
| `tags` | `object` | `{ scenario: name, managedBy: 'bicep' }` | Tags applied to all resources. |
| `userAssignedIdentities` | `userAssignedIdentitySpec[]` | _(required)_ | Array of User Assigned Managed Identities to create in the shared resource group `rg-templatebicep-{name}`. Names must be unique within the array. Fields: `name`. |
<!-- END GENERATED: parameters -->

Resource names are derived as:

* Resource group: `rg-templatebicep-{name}`
* User Assigned Managed Identity: as specified by each `userAssignedIdentities[].name` entry

## Outputs

<!-- BEGIN GENERATED: outputs -->
| Output | Type | Description |
| --- | --- | --- |
| `resourceGroupId` | `string` | The resource ID of the created resource group. |
| `resourceGroupName` | `string` | The name of the created resource group. |
| `resourceGroupLocation` | `string` | The location of the created resource group. |
| `userAssignedIdentities` | `array` | Array of created User Assigned Managed Identities (same order as the `userAssignedIdentities` input parameter), each with `id`, `name`, `principalId`, `clientId`, and `tenantId`. |
<!-- END GENERATED: outputs -->

## Usage

Deploy with the bundled `bicepparam` file:

```bash
az deployment sub create \
  --location japaneast \
  --template-file main.bicep \
  --parameters main.bicepparam
```

Using the repository `Makefile`:

```bash
make deploy SCENARIO=user_assigned_managed_identity
```

## Architecture

<!-- BEGIN GENERATED: architecture -->
```text
infra/
├── modules/
│   ├── naming/main.bicep
│   ├── resource_group/main.bicep
│   └── user_assigned_managed_identity/main.bicep
└── scenarios/
    └── user_assigned_managed_identity/
        ├── main.bicep
        ├── main.bicepparam
        ├── main.json
        └── README.md
```
<!-- END GENERATED: architecture -->

The scenario targets `subscription` scope and first creates the resource group, then deploys all UAMIs into it using `dependsOn` to ensure correct ordering. Each UAMI in `userAssignedIdentities` is deployed as a separate module instance via a `for` loop.
