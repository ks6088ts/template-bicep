targetScope = 'subscription'

// ------------------
//    PARAMETERS
// ------------------

@description('The name of the scenario, used to derive the generated name')
@minLength(1)
@maxLength(64)
param name string

@description('The location, used as a seed of the generated name')
param location string

// ------------------
//    VARIABLES
// ------------------

var randomName = '${name}-${uniqueString(subscription().id, location, name)}'

// ------------------
//    RESOURCES
// ------------------

// ------------------
//    OUTPUTS
// ------------------

@description('A deterministic unique name generated from the subscription, location, and scenario name')
output randomName string = randomName
