output "resource_group_name" {
  value = azurerm_resource_group.rg.name
}

output "container_public_ip" {
  value = azurerm_container_group.aci.ip_address
}

output "container_fqdn" {
  value = azurerm_container_group.aci.fqdn
}

output "app_url" {
  value = "http://${azurerm_container_group.aci.fqdn}"
}
