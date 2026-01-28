###############################
# Content Safety (Cognitive Service) Account
# Uses the Azure Verified Module for Cognitive Services
# Content Safety provides AI-powered content moderation capabilities
###############################

module "content_safety" {
  source              = "Azure/avm-res-cognitiveservices-account/azurerm"
  version             = "0.10.1"
  location            = var.location
  resource_group_name = var.resourceGroupName
  name                = "cs-${var.application_name}-${var.environment}-${var.location_shortcode}-01"
  kind                = "ContentSafety"
  sku_name            = "S0"
  tags                = var.tags
  # Custom subdomain is required for private endpoint connectivity
  custom_subdomain_name = "cs-${var.application_name}-${var.environment}-${var.location_shortcode}-01"
  private_endpoints = {
    endpoint1 = {
      name               = "pe-cs-${var.application_name}-${var.environment}-${var.location_shortcode}-01"
      subnet_resource_id = var.privateEndpointSubnetId
      private_dns_zone_resource_ids = [
        var.private_dns_zone_ids.cognitive
      ]
      tags = var.tags
    }
  }
  public_network_access_enabled = false
}

########################################
# API Management Backend Configuration
# Registers Content Safety as a backend in APIM for policy routing
########################################

resource "azurerm_api_management_backend" "content_safety" {
  # Backend name must match the reference in APIM policy.xml
  name                = "content-safety-backend"
  resource_group_name = var.resourceGroupName
  api_management_name = module.apim.name
  protocol            = "http"
  url                 = module.content_safety.endpoint
  description         = "Content Safety Backend"
  depends_on          = [module.content_safety]
}

########################################
# Content Safety Blocklists
# Dynamically creates blocklists from API configurations
# Aggregates blocklists declared in content_safety.blocklists across APIs
########################################

resource "azapi_resource" "content_safety_blocklist" {
  for_each  = local.distinct_blocklists
  type      = "Microsoft.CognitiveServices/accounts/raiBlocklists@2025-06-01"
  name      = each.value.name
  parent_id = module.content_safety.resource_id

  body = {
    properties = {
      description = each.value.description
    }
  }

  response_export_values = ["*"]
}

########################################
# Content Safety Blocklist Items (Currently Disabled)
# TODO: Re-enable when Terraform azapi provider supports this resource type
# This resource would create individual blocklist items with pattern matching
########################################
# resource "azapi_resource" "content_safety_blocklist_item" {
#   for_each  = local.blocklist_items
#   type      = "Microsoft.CognitiveServices/accounts/raiBlocklists/raiBlocklistItems@2025-06-01"
#   # Generate unique name using MD5 hash of the pattern (truncated to 12 chars)
#   name      = format("item-%s", substr(md5(each.value.pattern), 0, 12))
#   parent_id = azapi_resource.content_safety_blocklist[each.value.name].id
#   body = {
#     properties = {
#       pattern = each.value.pattern
#       isRegex = try(each.value.isRegex, false)
#     }
#   }
#
#   response_export_values = ["*"]
#   depends_on             = [azapi_resource.content_safety_blocklist]
# }

########################################
# RBAC Role Assignment
# Grants APIM managed identity access to Content Safety service
########################################

resource "azurerm_role_assignment" "apim_cognitive_services_reader" {
  scope = module.content_safety.resource_id
  # Cognitive Services User role allows read access and inference operations
  role_definition_id = one(data.azurerm_role_definition.cognitive_services_user[*].role_definition_id)
  principal_id       = azurerm_user_assigned_identity.apimIdentity.principal_id
  principal_type     = "ServicePrincipal"
  depends_on         = [module.content_safety]
}
