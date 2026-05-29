data "azurerm_client_config" "current" {}

resource "azurerm_key_vault" "kv" {
  name                        = "sleekly-${var.environment}-kv"
  location                    = var.location
  resource_group_name         = var.resource_group_name
  enabled_for_disk_encryption = true
  tenant_id                   = data.azurerm_client_config.current.tenant_id
  soft_delete_retention_days  = 7
  purge_protection_enabled    = false

  sku_name = "standard"

  access_policy {
    tenant_id = data.azurerm_client_config.current.tenant_id
    object_id = data.azurerm_client_config.current.object_id

    secret_permissions = [
      "Get", "List", "Set", "Delete", "Purge", "Recover"
    ]
  }
}

# User Assigned Identity for Workload Identity
resource "azurerm_user_assigned_identity" "workload_identity" {
  name                = "sleekly-${var.environment}-workload-identity"
  location            = var.location
  resource_group_name = var.resource_group_name
}

resource "azurerm_key_vault_access_policy" "workload_identity_access" {
  key_vault_id = azurerm_key_vault.kv.id
  tenant_id    = data.azurerm_client_config.current.tenant_id
  object_id    = azurerm_user_assigned_identity.workload_identity.principal_id

  secret_permissions = [
    "Get", "List"
  ]
}

# Create Federated Credentials for the three microservices
resource "azurerm_federated_identity_credential" "auth" {
  name                = "sleekly-auth-federated"
  resource_group_name = var.resource_group_name
  audience            = ["api://AzureADTokenExchange"]
  issuer              = var.oidc_issuer_url
  parent_id           = azurerm_user_assigned_identity.workload_identity.id
  subject             = "system:serviceaccount:sleekly-${var.environment}:sleekly-auth"
}

resource "azurerm_federated_identity_credential" "canvas" {
  name                = "sleekly-canvas-federated"
  resource_group_name = var.resource_group_name
  audience            = ["api://AzureADTokenExchange"]
  issuer              = var.oidc_issuer_url
  parent_id           = azurerm_user_assigned_identity.workload_identity.id
  subject             = "system:serviceaccount:sleekly-${var.environment}:sleekly-canvas"
}

resource "azurerm_federated_identity_credential" "journal" {
  name                = "sleekly-journal-federated"
  resource_group_name = var.resource_group_name
  audience            = ["api://AzureADTokenExchange"]
  issuer              = var.oidc_issuer_url
  parent_id           = azurerm_user_assigned_identity.workload_identity.id
  subject             = "system:serviceaccount:sleekly-${var.environment}:sleekly-journal"
}

variable "location" {}
variable "environment" {}
variable "resource_group_name" {}
variable "oidc_issuer_url" {}

output "keyvault_id" {
  value = azurerm_key_vault.kv.id
}

output "keyvault_uri" {
  value = azurerm_key_vault.kv.vault_uri
}

output "workload_identity_client_id" {
  value = azurerm_user_assigned_identity.workload_identity.client_id
}
