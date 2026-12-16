param location string = resourceGroup().location

param virtualNetworkName string
param virtualNetworkAddressSpace string

param containerAppsSubnetName string
@description('Address space to allocate for the Container Apps subnet. Note that a subnet of at least /23 is required, and it must occupied exclusively by the Container Apps Environment and its Apps.')
param containerAppsSubnetAddressSpace string
param containerAppsEnvironmentUseWorkloadProfiles bool
@description('Whether to route the Container Apps subnet\'s outbound traffic through a NAT Gateway with a static public IP. Container Apps supports this only in workload profiles environments, so it is skipped otherwise.')
param containerAppsSubnetProvisionNatGateway bool
param containerAppsSubnetNatGatewayName string
param containerAppsSubnetNatGatewayPublicIpName string

param privateEndpointsSubnetName string
@description('Address space to allocate for Private Endpoints')
param privateEndpointsSubnetAddressSpace string

param provisionServicesVM bool
param servicesVmSubnetName string
@description('Address space to allocate for the services VM. Note that a subnet of at least /29 is required.')
param servicesVmSubnetAddressSpace string

var provisionNatGateway = containerAppsSubnetProvisionNatGateway && containerAppsEnvironmentUseWorkloadProfiles

module natGateway './nat-gateway.bicep' = if (provisionNatGateway) {
  name: 'nat-gateway'
  params: {
    location: location
    name: containerAppsSubnetNatGatewayName
    publicIpName: containerAppsSubnetNatGatewayPublicIpName
  }
}

resource virtualNetwork 'Microsoft.Network/virtualNetworks@2023-11-01' = {
  name: virtualNetworkName
  location: location
  properties: {
    addressSpace: {
      addressPrefixes: [
        virtualNetworkAddressSpace
      ]
    }
  }
  // VERY IMPORTANT - the subnets property is deliberately excluded so that any subnets
  // that are not managed in the list below are untouched. Adding subnets: [] would result
  // in the existing subnets on the VNet being destroyed.
}

// SUBNETS
// Each subnet must wait for the previous one to be created, otherwise simultaneous operations will try to update the VNet and fail - hence the dependsOn properties

resource containerAppsSubnet 'Microsoft.Network/virtualNetworks/subnets@2023-11-01' = {
  name: containerAppsSubnetName
  parent: virtualNetwork
  properties: {
    addressPrefix: containerAppsSubnetAddressSpace
    delegations: containerAppsEnvironmentUseWorkloadProfiles ? [
      {
        name: 'Microsoft.App/environments'
        properties: {
          serviceName: 'Microsoft.App/environments'
        }
      }
    ]: []
    natGateway: provisionNatGateway ? {
      id: natGateway!.outputs.natGatewayId
    } : null
    serviceEndpoints: [
      {
        service: 'Microsoft.Storage'
      }
      {
        service: 'Microsoft.KeyVault'
      }
    ]
  }
}

resource privateEndpointsSubnet 'Microsoft.Network/virtualNetworks/subnets@2023-11-01' = {
  name: privateEndpointsSubnetName
  parent: virtualNetwork
  dependsOn: [containerAppsSubnet]
  properties: {
    addressPrefix: privateEndpointsSubnetAddressSpace
  }
}

resource servicesVmSubnet 'Microsoft.Network/virtualNetworks/subnets@2023-11-01' = if (provisionServicesVM) {
  name: servicesVmSubnetName
  parent: virtualNetwork
  dependsOn: [privateEndpointsSubnet]
  properties: {
    addressPrefix: servicesVmSubnetAddressSpace
  }
}
