output "backendUrl" {
  value = "${module.apim.name}.azure-api.net"
}

output "apimName" {
  value = module.apim.name
}

output "subscription_ids" {
  description = "Map of APIM subscription names to their subscription IDs"
  value       = { for k, v in azurerm_api_management_subscription.subscriptions : k => v.subscription_id }
}