#-------------------------------
# Creation of Finops Resources
#-------------------------------

# This file creates resources for FinOps (Financial Operations) tracking and analysis:
# - Custom Log Analytics tables for storing pricing and quota data
# - Data Collection Rules (DCR) for ingesting data into the custom tables
# - Role assignments for data ingestion permissions
# - Workbooks for cost analysis visualization

// ------------------------------
// Log Analytics Custom Tables (azapi)
// ------------------------------

# Custom table for storing Azure OpenAI model pricing information
# Used to track costs per model, deployment, and region
resource "azapi_resource" "pricing_table" {
  type      = "Microsoft.OperationalInsights/workspaces/tables@2023-09-01"
  name      = "PRICING_CL"
  parent_id = module.log_analytics_workspace.resource_id

  body = {
    properties = {
      # Maximum retention of 12 years for long-term cost analysis
      totalRetentionInDays = 4383
      plan                 = "Analytics"
      schema = {
        name        = "PRICING_CL"
        description = "OpenAI models pricing table for ${module.log_analytics_workspace.resource_id}"
        columns = [
          { name = "TimeGenerated", type = "datetime" },     # Timestamp of the pricing record
          { name = "Id", type = "string" },                  # Unique identifier for the pricing entry
          { name = "Model", type = "string" },               # Model name (e.g., gpt-4, gpt-35-turbo)
          { name = "DeploymentName", type = "string" },      # AOAI deployment name
          { name = "CostPerInputUnit", type = "real" },      # Cost per input token/unit
          { name = "CostPerOutputUnit", type = "real" },     # Cost per output token/unit
          { name = "UnitOfMeasure", type = "int" },          # Number of tokens per unit (e.g., 1000)
          { name = "FixedCost", type = "real" },             # Any fixed costs associated with the model
          { name = "Currency", type = "string" },            # Currency code (e.g., USD)
          { name = "CalculationMethod", type = "string" },   # Method used for cost calculation
          { name = "Region", type = "string" }               # Azure region for the deployment
        ]
      }
      # Interactive retention period of 2 years
      retentionInDays = 730
    }
  }

  response_export_values = ["id"]
}

# Custom table for storing APIM subscription quota information
# Used to track cost quotas assigned to each subscription
resource "azapi_resource" "subscription_quota_table" {
  type      = "Microsoft.OperationalInsights/workspaces/tables@2023-09-01"
  name      = "SUBSCRIPTION_QUOTA_CL"
  parent_id = module.log_analytics_workspace.resource_id

  body = {
    properties = {
      # Maximum retention of 12 years for long-term quota tracking
      totalRetentionInDays = 4383
      plan                 = "Analytics"
      schema = {
        name        = "SUBSCRIPTION_QUOTA_CL"
        description = "APIM subscriptions quota table for ${module.log_analytics_workspace.resource_id}"
        columns = [
          { name = "TimeGenerated", type = "datetime" },   # Timestamp of the quota record
          { name = "Subscription", type = "string" },      # APIM subscription identifier
          { name = "CostQuota", type = "real" },           # Allocated cost quota amount
          { name = "Currency", type = "string" }           # Currency code (e.g., USD)
        ]
      }
      # Interactive retention period of 2 years
      retentionInDays = 730
    }
  }

  response_export_values = ["id"]
}

// ------------------------------
// Data Collection Rules (azapi)
// ------------------------------

# Data Collection Rule for ingesting pricing data into the PRICING_CL table
# Enables direct ingestion via the Logs Ingestion API
resource "azapi_resource" "pricing_dcr" {
  type      = "Microsoft.Insights/dataCollectionRules@2023-03-11"
  name      = "dcr-pricing-llm"
  location  = var.location
  parent_id = "/subscriptions/${data.azurerm_client_config.current.subscription_id}/resourceGroups/${var.resourceGroupName}"

  body = {
    kind = "Direct" # Direct ingestion mode for custom data
    properties = {
      # Define the schema for incoming JSON data
      streamDeclarations = {
        "Custom-Json-${azapi_resource.pricing_table.name}" = {
          columns = [
            { name = "TimeGenerated", type = "datetime" },
            { name = "Id", type = "string" },
            { name = "Model", type = "string" },
            { name = "DeploymentName", type = "string" },
            { name = "CostPerInputUnit", type = "real" },
            { name = "CostPerOutputUnit", type = "real" },
            { name = "UnitOfMeasure", type = "int" },
            { name = "FixedCost", type = "real" },
            { name = "Currency", type = "string" },
            { name = "CalculationMethod", type = "string" },
            { name = "Region", type = "string" }
          ]
        }
      }
      # Target Log Analytics workspace
      destinations = {
        logAnalytics = [
          {
            workspaceResourceId = module.log_analytics_workspace.resource_id
            name                = "law"
          }
        ]
      }
      # Data flow configuration - no transformation applied
      dataFlows = [
        {
          streams      = ["Custom-Json-${azapi_resource.pricing_table.name}"]
          destinations = ["law"]
          transformKql = "source" # Pass-through transformation
          outputStream = "Custom-${azapi_resource.pricing_table.name}"
        }
      ]
    }
  }

  response_export_values = ["id", "properties.immutableId"]

  depends_on = [azapi_resource.pricing_table]
}

# Data Collection Rule for ingesting subscription quota data into the SUBSCRIPTION_QUOTA_CL table
# Enables direct ingestion via the Logs Ingestion API
resource "azapi_resource" "subscription_quota_dcr" {
  type      = "Microsoft.Insights/dataCollectionRules@2023-03-11"
  name      = "dcr-quota-subscription-apim"
  location  = var.location
  parent_id = "/subscriptions/${data.azurerm_client_config.current.subscription_id}/resourceGroups/${var.resourceGroupName}"

  body = {
    kind = "Direct" # Direct ingestion mode for custom data
    properties = {
      # Define the schema for incoming JSON data
      streamDeclarations = {
        "Custom-Json-${azapi_resource.subscription_quota_table.name}" = {
          columns = [
            { name = "TimeGenerated", type = "datetime" },
            { name = "Subscription", type = "string" },
            { name = "CostQuota", type = "real" },
            { name = "Currency", type = "string" }
          ]
        }
      }
      # Target Log Analytics workspace
      destinations = {
        logAnalytics = [
          {
            workspaceResourceId = module.log_analytics_workspace.resource_id
            name                = "law"
          }
        ]
      }
      # Data flow configuration - no transformation applied
      dataFlows = [
        {
          streams      = ["Custom-Json-${azapi_resource.subscription_quota_table.name}"]
          destinations = ["law"]
          transformKql = "source" # Pass-through transformation
          outputStream = "Custom-${azapi_resource.subscription_quota_table.name}"
        }
      ]
    }
  }

  response_export_values = ["id"]

  depends_on = [azapi_resource.subscription_quota_table]
}

// ------------------------------
// Role Assignments for Data Ingestion
// ------------------------------

# Grant Monitoring Metrics Publisher role on the pricing DCR
# This allows the deployer to ingest pricing data via the Logs Ingestion API
# Note: Change principal_type to "ServicePrincipal" when using managed identities
resource "azurerm_role_assignment" "pricing_dcr_publisher_script" {
  scope              = azapi_resource.pricing_dcr.id
  role_definition_id = local.monitoring_metrics_publisher_role_id
  principal_id       = local.deployer_object_id
  principal_type     = "User"
}

# Grant Monitoring Metrics Publisher role on the subscription quota DCR
# This allows the deployer to ingest quota data via the Logs Ingestion API
# Note: Change principal_type to "ServicePrincipal" when using managed identities
resource "azurerm_role_assignment" "subscription_quota_dcr_publisher" {
  scope              = azapi_resource.subscription_quota_dcr.id
  role_definition_id = local.monitoring_metrics_publisher_role_id
  principal_id       = local.deployer_object_id
  principal_type     = "User"
}

// ------------------------------
// Cost Analysis Workbooks
// ------------------------------

# Generate a unique identifier for the workbook resource
resource "random_uuid" "cost_analysis_workbook" {
}

# Azure Monitor Workbook for cost analysis visualization
# Provides dashboards and reports for analyzing LLM usage costs
resource "azurerm_application_insights_workbook" "cost_analysis" {
  name                = random_uuid.cost_analysis_workbook.result
  resource_group_name = var.resourceGroupName
  location            = var.location
  display_name        = "Cost Analysis"
  source_id           = lower(module.log_analytics_workspace.resource_id)
  category            = "workbook"

  # Load workbook template and inject the workspace ID
  data_json = replace(
    file("${path.module}/workbooks/cost-analysis.json"),
    "{workspace-id}",
    lower(module.log_analytics_workspace.resource_id)
  )
}