---
name: add-scenario
description: Add a new Bicep scenario to this repository, or add an Azure service to an existing one. Use when asked to create, scaffold, or extend a scenario or module under infra/.
---

# Add a scenario

Design rules are in [AGENTS.md](../../../AGENTS.md). Read them first.

## 1. Create the skeleton

```bash
make install-bicep
make new-scenario SCENARIO=<snake_case_name> DESCRIPTION="A Bicep scenario that provisions ..."
```

The skeleton creates only a resource group and already passes `make check`.

## 2. Add missing modules

List `infra/modules/` and reuse what exists. For a service without a module, create `infra/modules/<service>/main.bicep`:

- Use `infra/modules/log_analytics_workspace/main.bicep` as the pattern for a single resource.
- Use `infra/modules/storage_account/main.bicep` as the pattern for child resources and exported types.
- Confirm the API version and the properties in the Microsoft Learn template reference. Do not guess them.

If the service needs role assignments or diagnostics, add its `targetKind` to `role_assignment` or `diagnostic_settings`.

## 3. Compose the scenario

Edit `main.bicep`, using `infra/scenarios/storage_account/main.bicep` as the pattern. It shows naming, imported types, optional observability, and role assignments. Copy only the parts that the scenario needs.

In `main.bicepparam`, set the values that differ from the defaults, and show optional parameters as comments.

## 4. Document

In the scenario README, replace the Overview text and add what a user needs after deployment, such as how to connect. Leave the generated blocks alone.

## 5. Verify

```bash
make fix docs
make check
make test SCENARIO=<name>
```

`make test` needs `az login`. If it is unavailable, say so in the result; CI runs what-if after the push.
Check in the what-if output that the resource names, SKUs, and security settings are the intended ones.
