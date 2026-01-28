#-------------------------------
# Log Analytics Workspace
# Central logging and monitoring workspace for Azure Monitor
#-------------------------------

module "log_analytics_workspace" {
  source                                             = "Azure/avm-res-operationalinsights-workspace/azurerm"
  version                                            = "0.4.2"
  location                                           = var.location
  name                                               = "law-${var.application_name}-${var.environment}-${var.location_shortcode}-01"
  resource_group_name                                = var.resourceGroupName
  log_analytics_workspace_internet_ingestion_enabled = true
  log_analytics_workspace_internet_query_enabled     = true
  tags                                               = var.tags
}

#-------------------------------
# Application Insights
# Application performance monitoring and diagnostics
#-------------------------------

module "shared_apim_insight" {
  source              = "Azure/avm-res-insights-component/azurerm"
  version             = "0.2.0"
  location            = var.location
  resource_group_name = var.resourceGroupName
  name                = "appi-${var.application_name}-${var.environment}-${var.location_shortcode}-01"
  workspace_id        = module.log_analytics_workspace.resource_id
  tags                = var.tags
}

#-------------------------------
# Application Insights Custom Metrics Configuration
# Enables custom metrics with dimensions for enhanced monitoring capabilities
# Note: Uses azapi provider as this setting is not available in the standard azurerm provider
#-------------------------------

resource "azapi_resource_action" "app_insights_custom_metrics" {
  type        = "Microsoft.Insights/components@2020-02-02"
  resource_id = module.shared_apim_insight.resource_id
  method      = "PATCH"

  body = {
    properties = {
      # Enable custom metrics with dimensions for multi-dimensional metric analysis
      CustomMetricsOptedInType = "WithDimensions"
    }
  }

  depends_on = [module.shared_apim_insight]
}