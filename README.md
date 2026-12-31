[![test](https://github.com/ks6088ts/template-bicep/actions/workflows/test.yml/badge.svg?branch=main)](https://github.com/ks6088ts/template-bicep/actions/workflows/test.yml?query=branch%3Amain)

# template-bicep

A GitHub template repository for Bicep

## Scenarios

<!-- BEGIN GENERATED: scenarios -->
| Scenario | Overview | Deploy To Azure |
| --- | --- | --- |
| [hello_world](./infra/scenarios/hello_world/README.md) | A minimal Bicep scenario demonstrating basic template structure and unique name generation | [![Deploy to Azure](https://aka.ms/deploytoazurebutton)](https://portal.azure.com/#create/Microsoft.Template/uri/https%3A%2F%2Fraw.githubusercontent.com%2Fks6088ts%2Ftemplate-bicep%2Frefs%2Fheads%2Fmain%2Finfra%2Fscenarios%2Fhello_world%2Fmain.json) |
| [microsoft_foundry](./infra/scenarios/microsoft_foundry/README.md) | A Bicep scenario that provisions Azure AI Foundry account, project, model deployments, and optional role assignments for any number of existing User Assigned Managed Identities, service principals, or users | [![Deploy to Azure](https://aka.ms/deploytoazurebutton)](https://portal.azure.com/#create/Microsoft.Template/uri/https%3A%2F%2Fraw.githubusercontent.com%2Fks6088ts%2Ftemplate-bicep%2Frefs%2Fheads%2Fmain%2Finfra%2Fscenarios%2Fmicrosoft_foundry%2Fmain.json) |
| [postgresql_flexible_server](./infra/scenarios/postgresql_flexible_server/README.md) | A Bicep scenario that provisions an Azure Database for PostgreSQL Flexible Server with Entra ID-only authentication, optional pgvector extension, and optional Azure Monitor observability | [![Deploy to Azure](https://aka.ms/deploytoazurebutton)](https://portal.azure.com/#create/Microsoft.Template/uri/https%3A%2F%2Fraw.githubusercontent.com%2Fks6088ts%2Ftemplate-bicep%2Frefs%2Fheads%2Fmain%2Finfra%2Fscenarios%2Fpostgresql_flexible_server%2Fmain.json) |
| [resource_group](./infra/scenarios/resource_group/README.md) | A Bicep scenario that provisions a single resource group via a reusable module | [![Deploy to Azure](https://aka.ms/deploytoazurebutton)](https://portal.azure.com/#create/Microsoft.Template/uri/https%3A%2F%2Fraw.githubusercontent.com%2Fks6088ts%2Ftemplate-bicep%2Frefs%2Fheads%2Fmain%2Finfra%2Fscenarios%2Fresource_group%2Fmain.json) |
| [storage_account](./infra/scenarios/storage_account/README.md) | A Bicep scenario that provisions a general-purpose Azure Storage Account with Entra ID-only authentication, pre-created containers/queues/tables/shares, and optional Azure Monitor observability | [![Deploy to Azure](https://aka.ms/deploytoazurebutton)](https://portal.azure.com/#create/Microsoft.Template/uri/https%3A%2F%2Fraw.githubusercontent.com%2Fks6088ts%2Ftemplate-bicep%2Frefs%2Fheads%2Fmain%2Finfra%2Fscenarios%2Fstorage_account%2Fmain.json) |
| [user_assigned_managed_identity](./infra/scenarios/user_assigned_managed_identity/README.md) | A Bicep scenario that provisions multiple User Assigned Managed Identities inside a dedicated resource group via reusable modules | [![Deploy to Azure](https://aka.ms/deploytoazurebutton)](https://portal.azure.com/#create/Microsoft.Template/uri/https%3A%2F%2Fraw.githubusercontent.com%2Fks6088ts%2Ftemplate-bicep%2Frefs%2Fheads%2Fmain%2Finfra%2Fscenarios%2Fuser_assigned_managed_identity%2Fmain.json) |
<!-- END GENERATED: scenarios -->

## Deploy with Azure Developer CLI (azd)

The repository ships with an [`azure.yaml`](./azure.yaml) so the whole repo can be deployed with `azd up`. The scenario is hardcoded via `infra.path` in `azure.yaml`. To switch scenarios, edit that line directly (search for the `FIXME:` comment).

```bash
# 1. Create a new azd environment (prompts for subscription and location)
azd env new resource_group

# 2. (Optional) Edit infra.path in azure.yaml to point to a different scenario,
#    e.g. infra/scenarios/resource_group

# 3. Provision Azure resources
azd up
```

To tear down:

```bash
azd down
```

### How scenario selection works

* [`azure.yaml`](./azure.yaml) points `infra.path` at a scenario directory under [`infra/scenarios/`](./infra/scenarios/) (default: `resource_group`).
* To switch scenarios with `azd`, edit `infra.path` in `azure.yaml` directly.
* Each scenario remains independently deployable via the per-scenario `Makefile` targets (`make deploy SCENARIO=resource_group`).

## Add a scenario

```bash
make install-bicep                                   # once: install the pinned Bicep CLI
make new-scenario SCENARIO=<name> DESCRIPTION="..."  # create a skeleton that already passes `make check`
make fix docs                                        # after editing: format, build main.json, update READMEs
make check                                           # static checks, no Azure login required
make test SCENARIO=<name>                            # what-if against your subscription
```

Design rules are defined in [AGENTS.md](./AGENTS.md). GitHub Copilot can follow them through the [`scenario-author` agent](./.github/agents/scenario-author.agent.md) or the [`add-scenario` skill](./.github/skills/add-scenario/SKILL.md).

To deploy the new scenario with `azd`, set `infra.path` in `azure.yaml` to `infra/scenarios/<name>` and run `azd up`.
