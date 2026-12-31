---
title: Resource Group Scenario
description: A Bicep scenario that provisions a single resource group via a reusable module
ms.date: 2026-05-11
---

# Resource Group Scenario

A skeleton Bicep scenario that provisions a single Azure resource group through a reusable module. It demonstrates the recommended layout for scenarios that depend on shared modules under `infra/modules/`.

## Overview

This scenario targets the subscription scope and delegates the actual resource group creation to the [`resource_group` module](../../modules/resource_group/main.bicep). The module is the single source of truth for the `Microsoft.Resources/resourceGroups` resource, and the scenario layer is responsible for:

* Composing inputs (name prefixes, default tags).
* Calling the module with explicit parameters.
* Surfacing the module outputs to deployment consumers.

## Parameters

<!-- BEGIN GENERATED: parameters -->
| Parameter | Type | Default | Description |
| --- | --- | --- | --- |
| `name` | `string` | _(required)_ | The name of the scenario, used to derive resource names. |
| `location` | `string` | _(required)_ | The location for the resource group. |
| `tags` | `object` | `{ scenario: name, managedBy: 'bicep' }` | Tags applied to the resource group. |
<!-- END GENERATED: parameters -->

The resource group name is derived as `rg-templatebicep-{name}`.

## Outputs

<!-- BEGIN GENERATED: outputs -->
| Output | Type | Description |
| --- | --- | --- |
| `resourceGroupId` | `string` | The resource ID of the created resource group. |
| `resourceGroupName` | `string` | The name of the created resource group. |
| `resourceGroupLocation` | `string` | The location of the created resource group. |
<!-- END GENERATED: outputs -->

## Usage

Deploy with the bundled `bicepparam` file:

```bash
az deployment sub create \
  --location japaneast \
  --template-file main.bicep \
  --parameters main.bicepparam
```

Or with inline parameters:

```bash
az deployment sub create \
  --location japaneast \
  --template-file main.bicep \
  --parameters name='resource_group' location='japaneast'
```

Using the repository `Makefile`:

```bash
make deploy SCENARIO=resource_group
```

## Architecture

<!-- BEGIN GENERATED: architecture -->
```text
infra/
├── modules/
│   ├── naming/main.bicep
│   └── resource_group/main.bicep
└── scenarios/
    └── resource_group/
        ├── main.bicep
        ├── main.bicepparam
        ├── main.json
        └── README.md
```
<!-- END GENERATED: architecture -->

The scenario targets `subscription` scope and invokes the module through a `module` declaration with a relative path. The module is itself subscription-scoped because resource groups are subscription-level resources.
