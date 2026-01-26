#############################################
# Data lookups: Existing AI Foundry accounts
# For each backend supplying ai_foundry details, verify the resource exists
# and fetch its endpoint (properties.endpoint) via AzAPI.
#############################################

# Retrieve current Azure client configuration (subscription, tenant, etc.)
data "azurerm_client_config" "current" {}

# Dynamically look up AI Foundry (Cognitive Services) accounts for backends
# that have ai_foundry configuration specified. Uses AzAPI to access
# the latest API version and retrieve endpoint properties.
data "azapi_resource" "ai_foundry" {
  for_each = {
    for b in var.apim_backends_config : b.name => b
    if try(b.ai_foundry, null) != null
  }

  type      = "Microsoft.CognitiveServices/accounts@2025-06-01"
  name      = each.value.ai_foundry.name
  parent_id = "/subscriptions/${each.value.ai_foundry.subscription_id}/resourceGroups/${each.value.ai_foundry.resource_group}"

  # Export properties to access endpoint and other configuration values
  response_export_values = ["properties"]
}

#############################################
# Role Definitions: Required for RBAC assignments
#############################################

# Azure AI User role - required for AI Foundry access
# Only fetched when there are AI Foundry backends configured
data "azurerm_role_definition" "azure_ai_user" {
  count = local.ai_foundry_lookup_scope == null ? 0 : 1

  name  = "Azure AI User"
  scope = local.ai_foundry_lookup_scope
}

# Cognitive Services User role - required for Cognitive Services API access
# Scoped to the current subscription
data "azurerm_role_definition" "cognitive_services_user" {
  name  = "Cognitive Services User"
  scope = "/subscriptions/${data.azurerm_client_config.current.subscription_id}"
}