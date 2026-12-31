targetScope = 'subscription'

import * as naming from '../../modules/naming/main.bicep'

// ------------------
//    PARAMETERS
// ------------------

@description('The name of the scenario, used to derive resource names')
@minLength(1)
@maxLength(64)
param name string

@description('The location for the resource group')
param location string

@description('Tags applied to the resource group')
param tags object = {
  scenario: name
  managedBy: 'bicep'
}

// ------------------
//    VARIABLES
// ------------------

var resourceGroupName = naming.resourceGroupName(name)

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

// ------------------
//    OUTPUTS
// ------------------

@description('The resource ID of the created resource group')
output resourceGroupId string = resourceGroup.outputs.id

@description('The name of the created resource group')
output resourceGroupName string = resourceGroup.outputs.name

@description('The location of the created resource group')
output resourceGroupLocation string = resourceGroup.outputs.location
