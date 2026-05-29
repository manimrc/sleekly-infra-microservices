resource "azurerm_kubernetes_cluster" "aks" {
  name                    = "sleekly-${var.environment}-aks"
  location                = var.location
  resource_group_name     = var.resource_group_name
  dns_prefix              = "sleekly-${var.environment}"
  private_cluster_enabled = true
  oidc_issuer_enabled     = true
  workload_identity_enabled = true

  network_profile {
    network_plugin      = "azure"
    network_data_plane  = "cilium"
    network_policy      = "cilium"
  }

  default_node_pool {
    name            = "systempool"
    node_count      = var.node_count
    vm_size         = var.vm_size
    vnet_subnet_id  = var.aks_subnet_id
    os_disk_size_gb = 128
  }

  identity {
    type = "SystemAssigned"
  }
}

variable "location" {}
variable "environment" {}
variable "resource_group_name" {}
variable "aks_subnet_id" {}
variable "node_count" {}
variable "vm_size" {}

output "cluster_name" {
  value = azurerm_kubernetes_cluster.aks.name
}

output "oidc_issuer_url" {
  value = azurerm_kubernetes_cluster.aks.oidc_issuer_url
}
