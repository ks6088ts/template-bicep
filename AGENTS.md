# Design rules

This repository composes reusable Bicep modules into independently deployable scenarios. This file is the single source of the rules; agents, skills, and READMEs link here instead of repeating them.

## Commands

| Command | Purpose | Azure login |
| --- | --- | --- |
| `make install-bicep` | Install the pinned Bicep CLI (`BICEP_VERSION` in the `Makefile`) | No |
| `make new-scenario SCENARIO=<name> DESCRIPTION="..."` | Create a skeleton that passes `make check` | No |
| `make fix docs` | Format, build every `main.json`, regenerate README blocks | No |
| `make check` | Run every static check. Never modifies files | No |
| `make test SCENARIO=<name>` | What-if deployment | Yes |

Run `make fix docs && make check` after every change under `infra/`. Run `make test` for the scenarios you changed when an Azure login is available. `make deploy` creates billable resources: run it only when the user asks for it.

## Layers

| Layer | Owns | Must not |
| --- | --- | --- |
| `infra/modules/<name>/main.bicep` | One resource type with its tightly coupled children, API versions, service constraints, secure defaults, parameter types | Decide names, regions, or environments |
| `infra/scenarios/<name>/main.bicep` | Resource names, composition, ordering, which features are optional, outputs | Declare resources directly (`existing` is allowed) |
| `infra/scenarios/<name>/main.bicepparam` | Values for one environment | Contain secrets or real principal IDs |

Three modules are shared building blocks. Extend them instead of copying their logic:

- `naming`: exported naming functions. No resources.
- `role_assignment`: one role on one resource, selected with `targetKind` + `targetName`.
- `role_assignments`: every combination of identities and roles on one resource. Scenarios use this one.

## Modules

- Take `name`, `location`, and `tags` (when the resource supports them). Output at least `id` and `name`.
- Default to the secure option: Entra ID authentication on, keys and passwords off.
- Export the type of every structured parameter with `@export()`, named `<thing>Spec`. Do not use untyped `array` or `object` for structured input.
- Use `@maxLength` on names. Do not add `@minLength` to names that callers build with `take()`: it causes BCP334 warnings.
- To support a new target in `role_assignment` or `diagnostic_settings`, add a `targetKind` value, an `existing` resource, and a conditional resource. Do not add target-specific parameters, and do not change the inputs of `guid()`: existing role assignments would be created again.
- Explain API version pins and forced ordering in a comment, and keep existing ones. The Foundry account, project, and model deployment stay on `2025-06-01`, and PostgreSQL child resources stay serialized: both avoid known service failures.

## Scenarios

- `targetScope` is `subscription`. Each scenario creates its own resource group, `rg-templatebicep-<name>`.
- Require `name` and `location`. Give every other parameter a default unless no sensible one exists. `tags` defaults to `{ scenario: name, managedBy: 'bicep' }`.
- Use snake_case for the directory, and the same name without underscores for `param name`.
- Build names with `naming.*`. Add `uniqueString(subscription().id, name)` when the name must be globally unique.
- Name module deployments with `naming.deploymentName(name, '<component>')`. Components are unique within the scenario.
- Deploy modules with `scope: az.resourceGroup(resourceGroupName)`. Pass names from variables, not from module outputs, because loop counts, scopes, and resource names must be known when the deployment starts. Then declare the ordering with `dependsOn`.
- Import structured parameter types from the module that owns them. Scalars with fixed choices use `@allowed`.
- Optional features are off by default: `enable<Feature> bool = false` for features such as observability, and empty arrays for identities. Read conditional modules with `module.?outputs.x ?? ''`.
- Grant roles to existing identities with these parameters: `existingUserAssignedIdentities`, `existingServicePrincipalObjectIds`, `existingUserObjectIds`, `roleDefinitionIds`.
- Changing the name of a parameter, output, or resource is a breaking change. Do it only when asked.

## Files and generated content

- Section order: `FUNCTIONS`, `TYPES`, `PARAMETERS`, `VARIABLES`, `EXISTING RESOURCES`, `RESOURCES`, `OUTPUTS`. Omit unused ones.
- Every parameter and output has `@description`. README tables are generated from it.
- Never edit `main.json` or README text between `BEGIN GENERATED` and `END GENERATED`. Commit both: the "Deploy to Azure" buttons read `main.json` from `main`.
- Write behavior, prerequisites, and connection examples in the README outside the generated blocks.

## Continuous integration

`.github/workflows/test.yml` runs `make check` on everything, then what-if. Feature branches run what-if only for scenarios that depend on changed files; `main`, scheduled, and manual runs cover all scenarios. New scenarios need no workflow changes.

A passing Trivy job is not proof of a secure configuration: Trivy does not inspect the nested templates that Bicep modules compile to. Review security settings in the module.
