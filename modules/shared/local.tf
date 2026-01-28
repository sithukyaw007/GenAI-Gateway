locals {
  monitoring_metrics_publisher_role_id = "/subscriptions/${data.azurerm_client_config.current.subscription_id}/providers/Microsoft.Authorization/roleDefinitions/3913510d-42f4-4e42-8a64-420c390055eb"
  deployer_object_id                   = data.azurerm_client_config.current.object_id
}