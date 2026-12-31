targetScope = 'subscription'

import * as naming from '../../modules/naming/main.bicep'
import { modelDeploymentSpec } from '../../modules/microsoft_foundry_model_deployment/main.bicep'
import { uamiReference } from '../../modules/role_assignments/main.bicep'

// ------------------
//    PARAMETERS
// ------------------

@description('The name of the scenario, used to derive resource names')
@minLength(1)
@maxLength(64)
param name string

@description('The location for the resource group and Azure AI Foundry resources')
param location string

@description('Tags applied to all resources')
param tags object = {
  scenario: name
  managedBy: 'bicep'
}

@description('Optional. Existing User Assigned Managed Identities (UAMI) to grant Azure AI Foundry inference permissions. Leave empty to skip.')
param existingUserAssignedIdentities uamiReference[] = []

@description('Optional. Object (principal) IDs of existing Microsoft Entra service principals to grant Azure AI Foundry inference permissions. Use the object ID of the Enterprise Application, not the application (client) ID. Leave empty to skip.')
param existingServicePrincipalObjectIds string[] = []

@description('Optional. Object IDs of existing Microsoft Entra users to grant Azure AI Foundry inference permissions. Leave empty to skip.')
param existingUserObjectIds string[] = []

@description('Disable local authentication (API keys) on the Azure AI Foundry account. Set to false to enable API key based authentication.')
param disableLocalAuth bool = true

@description('Enable Azure Monitor based observability resources (Log Analytics, Application Insights, diagnostic settings, and Foundry project tracing connection).')
param enableObservability bool = false

@description('The list of model deployments to create in Azure AI Foundry. Defaults target models broadly available in regions such as japaneast; override via main.bicepparam if the target region/quota differs.')
param models modelDeploymentSpec[] = [
  {
    name: 'gpt-5.4-mini'
    modelName: 'gpt-5.4-mini'
    modelVersion: '2026-03-17'
    modelFormat: 'OpenAI'
    skuName: 'GlobalStandard'
    skuCapacity: 50
  }
  {
    name: 'gpt-5'
    modelName: 'gpt-5'
    modelVersion: '2025-08-07'
    modelFormat: 'OpenAI'
    skuName: 'GlobalStandard'
    skuCapacity: 50
  }
  {
    name: 'text-embedding-3-large'
    modelName: 'text-embedding-3-large'
    modelFormat: 'OpenAI'
    skuName: 'Standard'
    skuCapacity: 50
  }
  {
    name: 'text-embedding-3-small'
    modelName: 'text-embedding-3-small'
    modelFormat: 'OpenAI'
    skuName: 'Standard'
    skuCapacity: 50
  }
]

@description('Role definition GUIDs assigned to every existing UAMI, service principal, and user at Azure AI Foundry account scope. Defaults to Cognitive Services OpenAI User.')
param roleDefinitionIds string[] = [
  '5e0bd9bd-7b93-4f28-af87-19fc36ad61bd'
]

// ------------------
//    VARIABLES
// ------------------

var foundryBaseName = replace(name, 'microsoft', '')
var resourceGroupName = naming.resourceGroupName(name)
var suffix = uniqueString(subscription().id, name)
var foundryAccountName = naming.hyphenatedName('aif-${foundryBaseName}${suffix}', 59)
var foundryProjectName = take('proj-${foundryBaseName}', 64)
var logAnalyticsWorkspaceName = naming.hyphenatedName('law-${name}', 63)
var applicationInsightsName = naming.hyphenatedName('appi-${name}', 260)
var foundryDiagnosticSettingsName = take('diag-${foundryAccountName}', 64)
var foundryAppInsightsConnectionName = take('appinsights-${foundryProjectName}', 64)

// ------------------
//    RESOURCES
// ------------------

module resourceGroup '../../modules/resource_group/main.bicep' = {
  name: naming.deploymentName(name, 'rg')
  params: {
    name: resourceGroupName
    location: location
    tags: tags
  }
}

module foundryAccount '../../modules/microsoft_foundry/main.bicep' = {
  name: naming.deploymentName(name, 'foundry-account')
  scope: az.resourceGroup(resourceGroupName)
  params: {
    name: foundryAccountName
    location: location
    tags: tags
    disableLocalAuth: disableLocalAuth
  }
  dependsOn: [resourceGroup]
}

module foundryProject '../../modules/microsoft_foundry_project/main.bicep' = {
  name: naming.deploymentName(name, 'foundry-project')
  scope: az.resourceGroup(resourceGroupName)
  params: {
    parentAccountName: foundryAccountName
    name: foundryProjectName
    location: location
    displayName: foundryProjectName
    tags: tags
  }
  dependsOn: [foundryAccount]
}

module logAnalyticsWorkspace '../../modules/log_analytics_workspace/main.bicep' = if (enableObservability) {
  name: naming.deploymentName(name, 'law')
  scope: az.resourceGroup(resourceGroupName)
  params: {
    name: logAnalyticsWorkspaceName
    location: location
    tags: tags
  }
  dependsOn: [resourceGroup]
}

module applicationInsights '../../modules/application_insights/main.bicep' = if (enableObservability) {
  name: naming.deploymentName(name, 'appi')
  scope: az.resourceGroup(resourceGroupName)
  params: {
    name: applicationInsightsName
    location: location
    workspaceResourceId: logAnalyticsWorkspace.?outputs.id ?? ''
    tags: tags
  }
}

module foundryDiagnosticSettings '../../modules/diagnostic_settings/main.bicep' = if (enableObservability) {
  name: naming.deploymentName(name, 'diag')
  scope: az.resourceGroup(resourceGroupName)
  params: {
    name: foundryDiagnosticSettingsName
    workspaceResourceId: logAnalyticsWorkspace.?outputs.id ?? ''
    targetKind: 'CognitiveServicesAccount'
    targetName: foundryAccountName
  }
  dependsOn: [
    foundryAccount
  ]
}

module foundryAppInsightsConnection '../../modules/microsoft_foundry_connection/main.bicep' = if (enableObservability) {
  name: naming.deploymentName(name, 'appinsights-connection')
  scope: az.resourceGroup(resourceGroupName)
  params: {
    parentAccountName: foundryAccountName
    name: foundryAppInsightsConnectionName
    parentProjectName: foundryProjectName
    category: 'AppInsights'
    target: applicationInsights.?outputs.id ?? ''
    credentialKey: applicationInsights.?outputs.connectionString ?? ''
    resourceId: applicationInsights.?outputs.id ?? ''
    location: location
    isSharedToAll: false
  }
  dependsOn: [
    foundryProject
  ]
}

@batchSize(1)
module modelDeployments '../../modules/microsoft_foundry_model_deployment/main.bicep' = [
  for (model, i) in models: {
    name: naming.deploymentName(name, 'model-${i}')
    scope: az.resourceGroup(resourceGroupName)
    params: {
      parentAccountName: foundryAccountName
      name: model.name
      modelName: model.modelName
      modelVersion: model.?modelVersion ?? ''
      modelFormat: model.?modelFormat ?? 'OpenAI'
      skuName: model.?skuName ?? 'GlobalStandard'
      skuCapacity: model.?skuCapacity ?? 50
      raiPolicyName: model.?raiPolicyName ?? ''
    }
    dependsOn: [foundryProject]
  }
]

module roleAssignments '../../modules/role_assignments/main.bicep' = {
  name: naming.deploymentName(name, 'roles')
  scope: az.resourceGroup(resourceGroupName)
  params: {
    targetKind: 'CognitiveServicesAccount'
    targetName: foundryAccountName
    userAssignedIdentities: existingUserAssignedIdentities
    servicePrincipalObjectIds: existingServicePrincipalObjectIds
    userObjectIds: existingUserObjectIds
    roleDefinitionIds: roleDefinitionIds
  }
  dependsOn: [foundryAccount]
}

// ------------------
//    OUTPUTS
// ------------------

@description('The resource ID of the created resource group')
output resourceGroupId string = resourceGroup.outputs.id

@description('The name of the created resource group')
output resourceGroupName string = resourceGroup.outputs.name

@description('The location of the created resource group')
output resourceGroupLocation string = resourceGroup.outputs.location

@description('The resource ID of the created Azure AI Foundry account')
output foundryAccountId string = foundryAccount.outputs.id

@description('The name of the created Azure AI Foundry account')
output foundryAccountName string = foundryAccount.outputs.name

@description('The endpoint of the created Azure AI Foundry account')
output foundryEndpoint string = foundryAccount.outputs.endpoint

@description('The resource ID of the created Azure AI Foundry project')
output foundryProjectId string = foundryProject.outputs.id

@description('The name of the created Azure AI Foundry project')
output foundryProjectName string = foundryProject.outputs.name

@description('The names of model deployments requested by this scenario')
output deployedModelNames array = [for model in models: model.name]

@description('The resource ID of the created Log Analytics workspace (empty when observability is disabled)')
output logAnalyticsWorkspaceId string = logAnalyticsWorkspace.?outputs.id ?? ''

@description('The resource ID of the created Application Insights component (empty when observability is disabled)')
output applicationInsightsId string = applicationInsights.?outputs.id ?? ''

@description('The connection string of the created Application Insights component (empty when observability is disabled)')
output applicationInsightsConnectionString string = applicationInsights.?outputs.connectionString ?? ''

@description('Resource IDs of role assignments granted to existing UAMIs, one per (UAMI, role) pair (empty when no UAMI is attached)')
output uamiRoleAssignmentIds string[] = roleAssignments.outputs.uamiRoleAssignmentIds

@description('Resource IDs of role assignments granted to existing service principals and users, one per (principal, role) pair (empty when none are attached)')
output principalRoleAssignmentIds string[] = roleAssignments.outputs.principalRoleAssignmentIds
