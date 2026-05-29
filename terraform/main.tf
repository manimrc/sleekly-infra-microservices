terraform {
  required_version = ">= 1.5.0"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.90.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.5.0"
    }
  }

  backend "azurerm" {
    resource_group_name  = "sleekly-terraform-rg"
    storage_account_name = "sleeklytfstate"
    container_name       = "tfstate"
    key                  = "prod.terraform.tfstate"
  }
}

provider "azurerm" {
  features {}
}

module "networking" {
  source              = "./modules/networking"
  location            = var.location
  environment         = var.environment
  resource_group_name = var.resource_group_name
  hub_vnet_cidr       = var.hub_vnet_cidr
  spoke_vnet_cidr     = var.spoke_vnet_cidr
  aks_subnet_cidr     = var.aks_subnet_cidr
  db_subnet_cidr      = var.db_subnet_cidr
}

module "aks" {
  source              = "./modules/aks"
  location            = var.location
  environment         = var.environment
  resource_group_name = var.resource_group_name
  aks_subnet_id       = module.networking.aks_subnet_id
  node_count          = var.aks_node_count
  vm_size             = var.aks_vm_size
}

module "security" {
  source              = "./modules/security"
  location            = var.location
  environment         = var.environment
  resource_group_name = var.resource_group_name
  oidc_issuer_url     = module.aks.oidc_issuer_url
}

module "database" {
  source              = "./modules/database"
  location            = var.location
  environment         = var.environment
  resource_group_name = var.resource_group_name
  spoke_vnet_id       = module.networking.spoke_vnet_id
  db_subnet_id        = module.networking.db_subnet_id
  db_sku_name         = var.db_sku_name
}
