import { roleTargetKind } from '../role_assignment/main.bicep'

// ------------------
//    TYPES
// ------------------

@export()
@description('Reference to an existing User Assigned Managed Identity (UAMI).')
type uamiReference = {
  @description('The name of the existing User Assigned Managed Identity.')
  name: string

  @description('The resource group name where the existing UAMI lives.')
  resourceGroup: string
}

type uamiRolePair = {
  @description('Index of the UAMI in `userAssignedIdentities` whose principalId receives the role.')
  uamiIndex: int

  @description('Role definition GUID to grant at the target resource scope.')
  roleDefinitionGuid: string
}

type principalRolePair = {
  @description('The Microsoft Entra principal (object) ID that receives the role.')
  principalId: string

  @description('The principal type for the role assignment.')
  principalType: 'ServicePrincipal' | 'User'

  @description('Role definition GUID to grant at the target resource scope.')
  roleDefinitionGuid: string
}

// ------------------
//    PARAMETERS
// ------------------

@description('Kind of the resource that the roles are scoped to.')
param targetKind roleTargetKind

@description('Name of the target resource.')
param targetName string

@description('Existing User Assigned Managed Identities that receive every role.')
param userAssignedIdentities uamiReference[] = []

@description('Object (principal) IDs of existing Microsoft Entra service principals that receive every role.')
param servicePrincipalObjectIds string[] = []

@description('Object IDs of existing Microsoft Entra users that receive every role.')
param userObjectIds string[] = []

@description('Role definition GUIDs granted to every identity.')
param roleDefinitionIds string[]

// ------------------
//    VARIABLES
// ------------------

// Cross-product each identity source with `roleDefinitionIds` into flat lists. Empty inputs
// naturally produce empty lists, so no guards are needed at the loop sites. UAMI principalIds are
// resolved inside the module loop because `for` counts must be known when the deployment starts.
var uamiRolePairs uamiRolePair[] = flatten(map(
  range(0, length(userAssignedIdentities)),
  uamiIndex => map(roleDefinitionIds, role => { uamiIndex: uamiIndex, roleDefinitionGuid: role })
))

var principals = concat(
  map(servicePrincipalObjectIds, id => { id: id, type: 'ServicePrincipal' }),
  map(userObjectIds, id => { id: id, type: 'User' })
)

var principalRolePairs principalRolePair[] = flatten(map(
  principals,
  principal =>
    map(roleDefinitionIds, role => {
      principalId: principal.id
      principalType: principal.type
      roleDefinitionGuid: role
    })
))

// Keeps nested deployment names unique when several targets share one resource group.
var deploymentSuffix = uniqueString(targetKind, targetName)

// ------------------
//    EXISTING RESOURCES
// ------------------

resource uamis 'Microsoft.ManagedIdentity/userAssignedIdentities@2024-11-30' existing = [
  for uami in userAssignedIdentities: {
    scope: resourceGroup(uami.resourceGroup)
    name: uami.name
  }
]

// ------------------
//    RESOURCES
// ------------------

module uamiRoleAssignments '../role_assignment/main.bicep' = [
  for (pair, i) in uamiRolePairs: {
    name: 'uami-role-${i}-${deploymentSuffix}'
    params: {
      targetKind: targetKind
      targetName: targetName
      principalId: uamis[pair.uamiIndex].properties.principalId
      principalType: 'ServicePrincipal'
      roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', pair.roleDefinitionGuid)
    }
  }
]

module principalRoleAssignments '../role_assignment/main.bicep' = [
  for (pair, i) in principalRolePairs: {
    name: 'principal-role-${i}-${deploymentSuffix}'
    params: {
      targetKind: targetKind
      targetName: targetName
      principalId: pair.principalId
      principalType: pair.principalType
      roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', pair.roleDefinitionGuid)
    }
  }
]

// ------------------
//    OUTPUTS
// ------------------

@description('Resource IDs of role assignments granted to User Assigned Managed Identities, one per (identity, role) pair.')
output uamiRoleAssignmentIds string[] = [for (pair, i) in uamiRolePairs: uamiRoleAssignments[i].outputs.id]

@description('Resource IDs of role assignments granted to service principals and users, one per (principal, role) pair.')
output principalRoleAssignmentIds string[] = [
  for (pair, i) in principalRolePairs: principalRoleAssignments[i].outputs.id
]
