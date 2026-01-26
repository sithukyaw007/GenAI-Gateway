#####################################################
########## Create infrastructure resources ##########
#####################################################

#####################################################
########## Resource Groups ##########
#####################################################

# Resource group for AI Hub resources (APIM, etc.)
module "resource_group_hub" {
  source   = "Azure/avm-res-resources-resourcegroup/azurerm"
  version  = "0.2.1"
  location = var.location
  name     = "rg-${var.application_name}-${var.environment}-${local.location_shortcode}-hub"
}

# Resource group for shared resources (monitoring, logging, etc.)
module "resource_group_shared" {
  source   = "Azure/avm-res-resources-resourcegroup/azurerm"
  version  = "0.2.1"
  location = var.location
  name     = "rg-${var.application_name}-${var.environment}-${local.location_shortcode}-shared"
}

#####################################################
########## Shared Resources ##########
#####################################################

# Shared infrastructure module containing common resources
# like Application Insights, Log Analytics Workspace, etc.
module "shared" {
  depends_on         = [module.resource_group_shared]
  source             = "./modules/shared"
  location           = var.location
  resourceGroupName  = module.resource_group_shared.name
  environment        = var.environment
  application_name   = var.application_name
  location_shortcode = local.location_shortcode
  tags               = local.tags
}

#####################################################
########## API Management ##########
#####################################################

# Azure API Management instance for GenAI Gateway
# Handles API routing, authentication, rate limiting, and monitoring
module "apim" {
  depends_on                  = [module.resource_group_hub, module.shared]
  source                      = "./modules/apim"
  location                    = var.location
  application_name            = var.application_name
  location_shortcode          = local.location_shortcode
  skuName                     = var.apim_sku
  resourceGroupName           = module.resource_group_hub.name
  environment                 = var.environment
  sharedResourceGroupName     = module.resource_group_shared.name
  tags                        = local.tags

  # Network configuration
  apimSubnetId                = var.subnet_id_apim
  privateEndpointSubnetId     = var.subnet_id_private_endpoint
  private_dns_zone_ids        = local.private_dns_zone_ids

  # Authentication
  apim_aad_app_client_id      = var.apim_aad_app_client_id

  # Monitoring integration from shared module
  instrumentationKey          = module.shared.instrumentationKey
  workspaceId                 = module.shared.workspaceId
  appInsightsId               = module.shared.appInsightsId

  # Dynamic APIM configuration for products, subscriptions, backends, and APIs
  apim_products_config        = var.apim_products_config
  apim_subscriptions_config   = var.apim_subscriptions_config
  apim_backends_config        = var.apim_backends_config
  apim_api_config             = var.apim_api_config
}
