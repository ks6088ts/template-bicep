targetScope = 'subscription'

import * as naming from '../../modules/naming/main.bicep'
import { blobContainerSpec, fileShareSpec, queueSpec, tableSpec } from '../../modules/storage_account/main.bicep'
import { uamiReference } from '../../modules/role_assignments/main.bicep'

// ------------------
//    PARAMETERS
// ------------------

@description('The name of the scenario, used to derive resource names')
@minLength(1)
@maxLength(64)
param name string

@description('The location for the resource group and Storage Account resources')
param location string

@description('Tags applied to all resources')
param tags object = {
  scenario: name
  managedBy: 'bicep'
}

@description('The SKU name for the Storage Account')
@allowed([
  'Standard_LRS'
  'Standard_GRS'
  'Standard_RAGRS'
  'Standard_ZRS'
  'Standard_GZRS'
  'Standard_RAGZRS'
  'Premium_LRS'
])
param skuName string = 'Standard_LRS'

@description('The kind for the Storage Account')
@allowed([
  'StorageV2'
  'BlockBlobStorage'
  'FileStorage'
])
param kind string = 'StorageV2'

@description('The access tier for the Storage Account (StorageV2 only)')
@allowed([
  'Hot'
  'Cool'
])
param accessTier string = 'Hot'

@description('When true, enables hierarchical namespace (Data Lake Storage Gen2). StorageV2 only.')
param enableHierarchicalNamespace bool = false

@description('Public network access setting')
@allowed([
  'Enabled'
  'Disabled'
])
param publicNetworkAccess string = 'Enabled'

@description('When true, allows Shared Key (account key / SAS) authorization. Defaults to false for Entra ID-only access.')
param allowSharedKeyAccess bool = false

@description('Blob containers to create')
param blobContainers blobContainerSpec[] = [
  {
    name: 'default'
  }
]

@description('Queues to create')
param queues queueSpec[] = [
  {
    name: 'default'
  }
]

@description('Tables to create')
param tables tableSpec[] = [
  {
    name: 'default'
  }
]

@description('File shares to create')
param fileShares fileShareSpec[] = [
  {
    name: 'default'
  }
]

@description('Optional. Existing User Assigned Managed Identities (UAMI) to grant storage data permissions. Leave empty to skip.')
param existingUserAssignedIdentities uamiReference[] = []

@description('Optional. Object (principal) IDs of existing Microsoft Entra service principals to grant storage data permissions. Use the object ID of the Enterprise Application, not the application (client) ID. Leave empty to skip.')
param existingServicePrincipalObjectIds string[] = []

@description('Optional. Object IDs of existing Microsoft Entra users to grant storage data permissions. Leave empty to skip.')
param existingUserObjectIds string[] = []

@description('Role definition GUIDs assigned to every existing UAMI, service principal, and user at Storage Account scope. Defaults to the Storage Blob / Queue / Table Data Contributor and Storage File Data Privileged Contributor roles.')
param roleDefinitionIds string[] = [
  'ba92f5b4-2d11-453d-a403-e96b0029c9fe'
  '974c5e8b-45b9-4653-ba55-5f855dd0fb88'
  '0a9a7e1f-b9d0-4cc4-a60d-0319b160aaa3'
  '69566ab7-960f-475b-8e7c-b3118f30c6bd'
]

@description('Enable Azure Monitor based observability resources (Log Analytics workspace and diagnostic settings).')
param enableObservability bool = false

// ------------------
//    VARIABLES
// ------------------

var resourceGroupName = naming.resourceGroupName(name)
var suffix = uniqueString(subscription().id, name)
var storageAccountName = naming.alphanumericName('st${name}${suffix}', 24)
var logAnalyticsWorkspaceName = naming.hyphenatedName('law-${name}', 63)
var storageDiagnosticSettingsName = take('diag-${storageAccountName}', 64)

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

module storageAccount '../../modules/storage_account/main.bicep' = {
  name: naming.deploymentName(name, 'storage')
  scope: az.resourceGroup(resourceGroupName)
  params: {
    name: storageAccountName
    location: location
    tags: tags
    skuName: skuName
    kind: kind
    accessTier: accessTier
    enableHierarchicalNamespace: enableHierarchicalNamespace
    publicNetworkAccess: publicNetworkAccess
    allowSharedKeyAccess: allowSharedKeyAccess
    blobContainers: blobContainers
    queues: queues
    tables: tables
    fileShares: fileShares
  }
  dependsOn: [resourceGroup]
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

module storageDiagnosticSettings '../../modules/diagnostic_settings/main.bicep' = if (enableObservability) {
  name: naming.deploymentName(name, 'diag')
  scope: az.resourceGroup(resourceGroupName)
  params: {
    name: storageDiagnosticSettingsName
    workspaceResourceId: logAnalyticsWorkspace.?outputs.id ?? ''
    targetKind: 'StorageAccount'
    targetName: storageAccountName
  }
  dependsOn: [
    storageAccount
  ]
}

module roleAssignments '../../modules/role_assignments/main.bicep' = {
  name: naming.deploymentName(name, 'roles')
  scope: az.resourceGroup(resourceGroupName)
  params: {
    targetKind: 'StorageAccount'
    targetName: storageAccountName
    userAssignedIdentities: existingUserAssignedIdentities
    servicePrincipalObjectIds: existingServicePrincipalObjectIds
    userObjectIds: existingUserObjectIds
    roleDefinitionIds: roleDefinitionIds
  }
  dependsOn: [storageAccount]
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

@description('The resource ID of the created Storage Account')
output storageAccountId string = storageAccount.outputs.id

@description('The name of the created Storage Account')
output storageAccountName string = storageAccount.outputs.name

@description('The blob endpoint of the created Storage Account')
output blobEndpoint string = storageAccount.outputs.blobEndpoint

@description('The queue endpoint of the created Storage Account')
output queueEndpoint string = storageAccount.outputs.queueEndpoint

@description('The table endpoint of the created Storage Account')
output tableEndpoint string = storageAccount.outputs.tableEndpoint

@description('The file endpoint of the created Storage Account')
output fileEndpoint string = storageAccount.outputs.fileEndpoint

@description('The dfs endpoint of the created Storage Account (meaningful when `enableHierarchicalNamespace` is true)')
output dfsEndpoint string = storageAccount.outputs.dfsEndpoint

@description('The names of blob containers created')
output blobContainerNames array = storageAccount.outputs.blobContainerNames

@description('The names of queues created')
output queueNames array = storageAccount.outputs.queueNames

@description('The names of tables created')
output tableNames array = storageAccount.outputs.tableNames

@description('The names of file shares created')
output fileShareNames array = storageAccount.outputs.fileShareNames

@description('The resource ID of the created Log Analytics workspace (empty when observability is disabled)')
output logAnalyticsWorkspaceId string = logAnalyticsWorkspace.?outputs.id ?? ''

@description('Resource IDs of role assignments granted to existing UAMIs, one per (UAMI, role) pair (empty when no UAMI is attached)')
output uamiRoleAssignmentIds string[] = roleAssignments.outputs.uamiRoleAssignmentIds

@description('Resource IDs of role assignments granted to existing service principals and users, one per (principal, role) pair (empty when none are attached)')
output principalRoleAssignmentIds string[] = roleAssignments.outputs.principalRoleAssignmentIds
