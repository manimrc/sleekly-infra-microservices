resource "azurerm_virtual_network" "hub" {
  name                = "sleekly-${var.environment}-hub-vnet"
  location            = var.location
  resource_group_name = var.resource_group_name
  address_space       = var.hub_vnet_cidr
}

resource "azurerm_virtual_network" "spoke" {
  name                = "sleekly-${var.environment}-spoke-vnet"
  location            = var.location
  resource_group_name = var.resource_group_name
  address_space       = var.spoke_vnet_cidr
}

resource "azurerm_subnet" "aks" {
  name                 = "AksNodesSubnet"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.spoke.name
  address_prefixes     = var.aks_subnet_cidr
}

resource "azurerm_subnet" "database" {
  name                 = "DatabasePrivateSubnet"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.spoke.name
  address_prefixes     = var.db_subnet_cidr

  delegation {
    name = "postgresql-delegation"
    service_delegation {
      name    = "Microsoft.DBforPostgreSQL/flexibleServers"
      actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
    }
  }
}

resource "azurerm_virtual_network_peering" "hub_to_spoke" {
  name                      = "hub-to-spoke"
  resource_group_name       = var.resource_group_name
  virtual_network_name      = azurerm_virtual_network.hub.name
  remote_virtual_network_id = azurerm_virtual_network.spoke.id
  allow_virtual_network_access = true
  allow_forwarded_traffic      = true
}

resource "azurerm_virtual_network_peering" "spoke_to_hub" {
  name                      = "spoke-to-hub"
  resource_group_name       = var.resource_group_name
  virtual_network_name      = azurerm_virtual_network.spoke.name
  remote_virtual_network_id = azurerm_virtual_network.hub.id
  allow_virtual_network_access = true
  allow_forwarded_traffic      = true
}

variable "location" {}
variable "environment" {}
variable "resource_group_name" {}
variable "hub_vnet_cidr" {}
variable "spoke_vnet_cidr" {}
variable "aks_subnet_cidr" {}
variable "db_subnet_cidr" {}

output "spoke_vnet_id" {
  value = azurerm_virtual_network.spoke.id
}

output "aks_subnet_id" {
  value = azurerm_subnet.aks.id
}

output "db_subnet_id" {
  value = azurerm_subnet.database.id
}
