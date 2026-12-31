---
title: Hello World Scenario
description: A minimal Bicep scenario demonstrating basic template structure and unique name generation
ms.date: 2026-02-17
---

# Hello World Scenario

A minimal Bicep template that demonstrates the basic structure of a Bicep scenario and generates a unique name using Azure's `uniqueString` function.

## Overview

This scenario serves as a starting point for understanding Bicep template structure. It creates a deterministic unique identifier based on the subscription ID, location, and provided name.

## Parameters

<!-- BEGIN GENERATED: parameters -->
| Parameter | Type | Default | Description |
| --- | --- | --- | --- |
| `name` | `string` | _(required)_ | The name of the scenario, used to derive the generated name. |
| `location` | `string` | _(required)_ | The location, used as a seed of the generated name. |
<!-- END GENERATED: parameters -->

## Outputs

<!-- BEGIN GENERATED: outputs -->
| Output | Type | Description |
| --- | --- | --- |
| `randomName` | `string` | A deterministic unique name generated from the subscription, location, and scenario name. |
<!-- END GENERATED: outputs -->

## Usage

Deploy the scenario using Azure CLI:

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
  --parameters name='hello_world' location='japaneast'
```

## Architecture

<!-- BEGIN GENERATED: architecture -->
```text
infra/
└── scenarios/
    └── hello_world/
        ├── main.bicep
        ├── main.bicepparam
        ├── main.json
        └── README.md
```
<!-- END GENERATED: architecture -->

This scenario targets the subscription scope (`targetScope = 'subscription'`) and uses the `uniqueString` function to generate a deterministic hash based on:

* Subscription ID
* Location
* Provided name

The generated name follows the pattern: `{name}-{uniqueHash}`
