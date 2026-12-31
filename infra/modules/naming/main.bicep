// ------------------
//    FUNCTIONS
// ------------------

@export()
@description('Name of the resource group that a scenario creates.')
func resourceGroupName(name string) string => 'rg-templatebicep-${name}'

@export()
@description('Lowercases a resource name, replaces underscores with hyphens, and truncates it to the service limit.')
func hyphenatedName(value string, maxLength int) string => take(toLower(replace(value, '_', '-')), maxLength)

@export()
@description('Lowercases a resource name, removes underscores and hyphens, and truncates it to the service limit.')
func alphanumericName(value string, maxLength int) string =>
  take(toLower(replace(replace(value, '_', ''), '-', '')), maxLength)

@export()
@description('Name of a module deployment. Only the scenario name is truncated to fit the 64-character ARM limit, so components stay unique.')
func deploymentName(name string, component string) string =>
  '${take(name, 64 - length('-${component}-deployment'))}-${component}-deployment'
