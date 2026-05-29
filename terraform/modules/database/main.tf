resource "random_password" "postgres_admin" {
  length  = 16
  special = true
}

resource "azurerm_private_dns_zone" "postgres" {
  name                = "sleekly.postgres.database.azure.com"
  resource_group_name = var.resource_group_name
}

resource "azurerm_private_dns_zone_virtual_network_link" "postgres" {
  name                  = "postgres-dns-link"
  resource_group_name   = var.resource_group_name
  private_dns_zone_name = azurerm_private_dns_zone.postgres.name
  virtual_network_id    = var.spoke_vnet_id
}

resource "azurerm_postgresql_flexible_server" "db" {
  name                          = "sleekly-${var.environment}-db"
  resource_group_name           = var.resource_group_name
  location                      = var.location
  version                       = "16"
  delegated_subnet_id           = var.db_subnet_id
  private_dns_zone_id           = azurerm_private_dns_zone.postgres.id
  public_network_access_enabled = false

  administrator_login    = "sleekly_admin"
  administrator_password = random_password.postgres_admin.result

  storage_mb = 32768
  sku_name   = var.db_sku_name

  zone = "1"

  high_availability {
    mode                      = "ZoneRedundant"
    standby_availability_zone = "2"
  }

  depends_on = [azurerm_private_dns_zone_virtual_network_link.postgres]
}

resource "azurerm_postgresql_flexible_server_database" "db" {
  name      = "sleekly"
  server_id = azurerm_postgresql_flexible_server.db.id
  collation = "en_US.utf8"
  charset   = "utf8"
}

variable "location" {}
variable "environment" {}
variable "resource_group_name" {}
variable "spoke_vnet_id" {}
variable "db_subnet_id" {}
variable "db_sku_name" {}

output "fqdn" {
  value = azurerm_postgresql_flexible_server.db.fqdn
}

output "admin_password" {
  value     = random_password.postgres_admin.result
  sensitive = true
}
