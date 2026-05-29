variable "location" {
  description: "The primary Azure region for resources"
  type        = string
  default     = "eastus2"
}

variable "environment" {
  description: "The deployment environment (dev, staging, prod)"
  type        = string
  default     = "prod"
}

variable "resource_group_name" {
  description: "The name of the main resource group"
  type        = string
  default     = "sleekly-prod-rg"
}

variable "hub_vnet_cidr" {
  description: "CIDR block for the hub Virtual Network"
  type        = list(string)
  default     = ["10.0.0.0/16"]
}

variable "spoke_vnet_cidr" {
  description: "CIDR block for the spoke Virtual Network"
  type        = list(string)
  default     = ["10.1.0.0/16"]
}

variable "aks_subnet_cidr" {
  description: "CIDR block for the AKS node pool subnet"
  type        = list(string)
  default     = ["10.1.0.0/22"]
}

variable "db_subnet_cidr" {
  description: "CIDR block for the database Private Endpoint subnet"
  type        = list(string)
  default     = ["10.1.4.0/27"]
}

variable "db_sku_name" {
  description: "Pricing tier SKU for PostgreSQL Flexible Server"
  type        = string
  default     = "MO_Standard_E4ds_v5"
}

variable "aks_node_count" {
  description: "Initial number of nodes in default AKS system pool"
  type        = number
  default     = 3
}

variable "aks_vm_size" {
  description: "VM Size for the AKS cluster nodes"
  type        = string
  default     = "Standard_D4s_v5"
}
