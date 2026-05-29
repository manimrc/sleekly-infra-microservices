output "resource_group_name" {
  value = var.resource_group_name
}

output "aks_cluster_name" {
  value = module.aks.cluster_name
}

output "aks_cluster_oidc_issuer_url" {
  value = module.aks.oidc_issuer_url
}

output "postgresql_fqdn" {
  value = module.database.fqdn
}

output "keyvault_uri" {
  value = module.security.keyvault_uri
}
