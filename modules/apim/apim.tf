#-------------------------------
# Creation of a Managed Identity for APIM
# This identity is used for authenticating APIM to backend services
#-------------------------------
resource "azurerm_user_assigned_identity" "apimIdentity" {
  name                = "uai-${var.application_name}-${var.environment}-${var.location_shortcode}-01"
  location            = var.location
  resource_group_name = var.resourceGroupName
}

#-------------------------------
# Creation of an internal APIM instance
# Uses the Azure Verified Module for API Management
#-------------------------------
module "apim" {
  source              = "Azure/avm-res-apimanagement-service/azurerm"
  version             = "0.0.5"
  name                = "apim-${var.application_name}-${var.environment}-${var.location_shortcode}-01"
  location            = var.location
  resource_group_name = var.resourceGroupName
  publisher_email     = "aigateway@microsoft.com"
  sku_name            = var.skuName

  # Configure user-assigned managed identity for backend authentication
  managed_identities = {
    system_assigned            = false
    user_assigned_resource_ids = [azurerm_user_assigned_identity.apimIdentity.id]
  }

  # VNet integration settings for internal network access
  virtual_network_type          = local.api_management_vnet_type
  virtual_network_subnet_id     = var.apimSubnetId
  public_network_access_enabled = true
  private_endpoints = {
    endpoint1 = {
      name               = "pe-apim-${var.application_name}-${var.environment}-${var.location_shortcode}-01"
      subnet_resource_id = var.privateEndpointSubnetId
      # Link to the private DNS zone we created
      private_dns_zone_resource_ids = [
        var.private_dns_zone_ids.apim
      ]
    }
  }
}

#-------------------------------
#Disable Public Network Access
#Applied after private endpoint is created to ensure connectivity
#-------------------------------
resource "azapi_update_resource" "apim_disable_public_network" {
  type        = "Microsoft.ApiManagement/service@2024-06-01-preview"
  resource_id = module.apim.resource_id

  body = {
    properties = {
      publicNetworkAccess = "Disabled"
    }
  }

  depends_on = [module.apim]
}

#-------------------------------
# Application Insights Logger
# Enables telemetry and diagnostics for API calls
#-------------------------------
resource "azapi_resource" "appinsights_logger" {
  type      = "Microsoft.ApiManagement/service/loggers@2024-06-01-preview"
  name      = "appinsights-logger"
  parent_id = module.apim.resource_id

  body = {
    properties = {
      isBuffered = false
      loggerType = "applicationInsights"
      resourceId = var.appInsightsId
      credentials = {
        instrumentationKey = var.instrumentationKey
      }
    }
  }
}

#-------------------------------
# Named Value for APIM Identity Client ID
# Used in policies for managed identity authentication
#-------------------------------
resource "azurerm_api_management_named_value" "apim_identity" {
  name                = "apim-identity"
  api_management_name = module.apim.name
  resource_group_name = var.resourceGroupName
  display_name        = "apim-identity"
  value               = azurerm_user_assigned_identity.apimIdentity.client_id
  secret              = true
}

#-------------------------------
# APIM Products
# Dynamic creation of products from configuration
# Products group APIs and define access policies
#-------------------------------
resource "azurerm_api_management_product" "products" {
  for_each = { for p in var.apim_products_config : p.name => p }

  display_name        = each.value.displayName
  product_id          = each.key
  api_management_name = module.apim.name
  resource_group_name = var.resourceGroupName
  published           = true
  approval_required   = false
}

#-------------------------------
# Product Policies
# Configures authentication, token limits, and other policies per product
#-------------------------------
resource "azurerm_api_management_product_policy" "productPolicies" {
  for_each = { for p in var.apim_products_config : p.name => p }

  product_id          = azurerm_api_management_product.products[each.key].product_id
  api_management_name = module.apim.name
  resource_group_name = var.resourceGroupName

  xml_content = <<-XML
  <policies>
    <inbound>
        <base />
        ${(try(each.value.enableEntraIdAuth, true) && length(trimspace(var.apim_aad_app_client_id)) > 0) ? <<-CS
        <!-- Entra ID (Azure AD) JWT validation for product-level authentication -->
        <validate-azure-ad-token tenant-id="${data.azurerm_client_config.current.tenant_id}" failed-validation-error-message="JWT validation failed for the product: ${each.key}. Please use an authorization header with valid JWT.">
              <audiences>
                  <audience>${var.apim_aad_app_client_id}</audience>
              </audiences>
              <required-claims>
                  <claim name="roles" match="any" separator=",">
                      <value>Product.${upper(substr(replace(each.key, " ", ""), 0, 1))}${substr(replace(each.key, " ", ""), 1, length(replace(each.key, " ", "")) - 1)}.all</value>
                  </claim>
              </required-claims>  
        </validate-azure-ad-token>
        CS
  : ""}

        ${try(each.value.usage_limits.enabled, false) ? <<-CS
        <!-- Token-based rate limiting per subscription -->
        <llm-token-limit counter-key='@(String.Concat(context.Subscription.Id,"-subscription-max-token"))' remaining-quota-tokens-header-name="x-sub-remaining-quota-tokens" remaining-tokens-header-name="x-sub-remaining-tpm-tokens" tokens-per-minute="${tostring(try(each.value.usage_limits.tokens_per_minute, 0))}" token-quota="${tostring(try(each.value.usage_limits.token_quota, 0))}" token-quota-period="${tostring(try(each.value.usage_limits.token_quota_period, "Daily"))}" estimate-prompt-tokens="false" />
        CS
: ""}
    </inbound>
    <backend>
        <base />
    </backend>
    <outbound>
        <base />
    </outbound>
    <on-error>
        <base />
    </on-error>
  </policies>
  XML
}

#-------------------------------
# Product-API Linking
# Associates APIs with their respective products
#-------------------------------
resource "azurerm_api_management_product_api" "product_api" {
  for_each = local.product_api_link_map

  api_management_name = module.apim.name
  resource_group_name = var.resourceGroupName
  product_id          = azurerm_api_management_product.products[each.value.product].product_id
  api_name            = each.value.api_name

  depends_on = [
    azurerm_api_management_api.apis
  ]
}

#-------------------------------
# Subscription Key Generation
# Creates unique keys for each subscription
#-------------------------------
resource "random_uuid" "subscription_key" {
  for_each = { for s in var.apim_subscriptions_config : s.name => s }
}

#-------------------------------
# APIM Subscriptions
# Dynamic creation of subscriptions linked to products
#-------------------------------
resource "azurerm_api_management_subscription" "subscriptions" {
  for_each = { for s in var.apim_subscriptions_config : s.name => s }

  api_management_name = module.apim.name
  resource_group_name = var.resourceGroupName
  product_id          = azurerm_api_management_product.products[each.value.product].id
  display_name        = each.value.displayName
  primary_key         = random_uuid.subscription_key[each.key].result
  allow_tracing       = false
  state               = "active"
}

#-------------------------------
# Backend Services
# Dynamic creation of backend endpoints for APIs
#-------------------------------
resource "azurerm_api_management_backend" "dynamic_backends" {
  for_each = local.processed_backends

  name                = each.value.name
  api_management_name = module.apim.name
  resource_group_name = var.resourceGroupName
  url                 = each.value.url
  protocol            = each.value.protocol
}

#-------------------------------
# Azure AI User Role Assignment
# Grants APIM identity access to AI Foundry accounts
# Required for managed identity authentication to Azure AI services
#-------------------------------
resource "azurerm_role_assignment" "ai_foundry_user" {
  # Group by composite key to avoid duplicate assignments
  for_each = {
    for k, group in {
      for b in var.apim_backends_config :
      "${b.ai_foundry.subscription_id}|${b.ai_foundry.resource_group}|${b.ai_foundry.name}" => b...
      if try(b.ai_foundry.name, null) != null && local.ai_foundry_lookup_scope != null
    } : k => group[0]
  }

  scope              = "/subscriptions/${each.value.ai_foundry.subscription_id}/resourceGroups/${each.value.ai_foundry.resource_group}/providers/Microsoft.CognitiveServices/accounts/${each.value.ai_foundry.name}"
  role_definition_id = one(data.azurerm_role_definition.azure_ai_user[*].role_definition_id)
  principal_id       = azurerm_user_assigned_identity.apimIdentity.principal_id
  principal_type     = "ServicePrincipal"

  depends_on = [azurerm_api_management_backend.dynamic_backends]
}

#-------------------------------
# API Resources
# Dynamic creation of APIs from configuration
# Only creates APIs with valid spec types matching local.api_spec_map
#-------------------------------
resource "azurerm_api_management_api_version_set" "version_sets" {
  for_each = local.api_version_sets

  name                = each.key
  api_management_name = module.apim.name
  resource_group_name = var.resourceGroupName
  display_name        = each.key
  versioning_scheme   = "Segment"
}

resource "azurerm_api_management_api" "apis" {
  for_each = {
    for name, cfg in local.apim_apis :
    name => cfg
    if contains(
      [for k in keys(local.api_spec_map) : lower(k)],
      lower(trimspace(try(cfg.spec_type, "")))
    )
  }

  name                  = each.key
  api_management_name   = module.apim.name
  resource_group_name   = var.resourceGroupName
  revision              = try(each.value.revision, "1")
  display_name          = try(each.value.display_name, each.key)
  path                  = try(each.value.path, each.key)
  protocols             = try(each.value.protocols, ["https"])
  subscription_required = try(each.value.subscription_required, true)
  service_url           = length(trimspace(try(each.value.service_url, ""))) > 0 ? each.value.service_url : null
  version               = length(trimspace(try(each.value.version, ""))) > 0 ? each.value.version : null
  version_set_id        = length(trimspace(try(each.value.version_set_name, ""))) > 0 ? azurerm_api_management_api_version_set.version_sets[each.value.version_set_name].id : null

  subscription_key_parameter_names {
    header = try(each.value.subscription_key_parameter_names.header, "apim-key")
    query  = try(each.value.subscription_key_parameter_names.query, "subscription-key")
  }

  # Import OpenAPI spec only if the file exists
  dynamic "import" {
    for_each = fileexists("${path.module}/api_specs/${local.spec_for_api[each.key]}") ? [1] : []
    content {
      content_format = "openapi+json"
      content_value  = file("${path.module}/api_specs/${local.spec_for_api[each.key]}")
    }
  }
}

#-------------------------------
# API Policies
# Configures backend routing, authentication, rate limiting,
# and content safety for each API
#-------------------------------
resource "azurerm_api_management_api_policy" "api_policies" {
  for_each = {
    for name, cfg in local.apim_apis :
    name => cfg
    if contains(
      [for k in keys(local.api_spec_map) : lower(k)],
      lower(trimspace(try(cfg.spec_type, "")))
    )
  }

  api_name            = each.key
  api_management_name = module.apim.name
  resource_group_name = var.resourceGroupName

  depends_on = [
    azurerm_api_management_api.apis,
    azurerm_api_management_named_value.apim_identity
  ]

  xml_content = <<-XML
<policies>
    <inbound>
            <base />
            ${try(each.value.backend_msi_auth.enabled, true) ? <<-CS
            <!-- Managed identity authentication to backend services -->
            <authentication-managed-identity resource="${try(each.value.backend_msi_auth.resource, "https://cognitiveservices.azure.com")}" client-id="{{apim-identity}}" output-token-variable-name="managed-id-access-token" ignore-error="false" />
            <set-header name="Authorization" exists-action="override">
                  <value>@("Bearer " + (string)context.Variables["managed-id-access-token"])</value>
            </set-header>
            CS
  : ""}
            <!-- Route to configured backend service -->
            <set-backend-service id="apim-generated-policy" backend-id="${each.value.backend_id}" />
            ${try(each.value.usage_limits.enabled, false) ? format(
    "<!-- API-level token rate limiting -->\n            <llm-token-limit counter-key='@(String.Concat(context.Api.Id,\"-api-max-token\"))' remaining-quota-tokens-header-name=\"x-api-remaining-quota-tokens\" remaining-tokens-header-name=\"x-api-remaining-tpm-tokens\" tokens-per-minute=\"%s\" token-quota=\"%s\" token-quota-period=\"%s\" estimate-prompt-tokens=\"false\" />",
    tostring(try(each.value.usage_limits.tokens_per_minute, 0)),
    tostring(try(each.value.usage_limits.token_quota, 0)),
    tostring(try(each.value.usage_limits.token_quota_period, "Daily"))
  ) : ""}
            <!-- Token usage tracking via Application Insights -->
            <include-fragment fragment-id="usage-tracking-with-appinsights" />
            ${try(each.value.content_safety.enabled, true) ? <<-CS
            <!-- Azure AI Content Safety filtering -->
            <llm-content-safety backend-id="content-safety-backend" shield-prompt="true">
                    <categories output-type="${try(each.value.content_safety.output_type, "EightSeverityLevels")}">
                          <category name="SelfHarm" threshold="${try(each.value.content_safety.thresholds.SelfHarm, 4)}" />
                          <category name="Hate" threshold="${try(each.value.content_safety.thresholds.Hate, 4)}" />
                          <category name="Violence" threshold="${try(each.value.content_safety.thresholds.Violence, 4)}" />
                          <category name="Sexual" threshold="${try(each.value.content_safety.thresholds.Sexual, 4)}" />
                    </categories>
                    ${length(try(each.value.content_safety.blocklists, [])) > 0 ? join("\n", [
  "<blocklists>",
  join("\n", distinct([for bl in try(each.value.content_safety.blocklists, []) : format("<id>%s</id>", bl.name)])),
  "</blocklists>"
]) : ""}
            </llm-content-safety>
            CS
: ""}
    </inbound>
    <backend>
            <base />
    </backend>
    <outbound>
            <base />
            ${try(each.value.spec_type == "DocumentIntelligence", false) ? <<-CS
            <!-- Header transformation for Document Intelligence responses -->
            <include-fragment fragment-id="header-transformation" />
            CS
: ""}
    </outbound>
    <on-error>
            <base />
    </on-error>
</policies>
XML
}

#-------------------------------
# Policy Fragment: Usage Tracking
# Reusable policy for tracking token consumption in Application Insights
#-------------------------------
resource "azurerm_api_management_policy_fragment" "usageTrackingWithAppInsightsPolicyFragment" {
  api_management_id = module.apim.resource_id
  name              = "usage-tracking-with-appinsights"
  format            = "rawxml"
  value             = file("${path.module}/policies/fragments/usage-tracking/usage-tracking-with-appinsights.xml")

  depends_on = [
    azapi_resource.appinsights_logger
  ]
}

#-------------------------------
# Policy Fragment: Header Transformation
# Reusable policy for Document Intelligence header transformations
#-------------------------------
resource "azurerm_api_management_policy_fragment" "headerTransformationPolicyFragment" {
  api_management_id = module.apim.resource_id
  name              = "header-transformation"
  format            = "rawxml"
  value             = file("${path.module}/policies/fragments/DocumentIntelligence/headertransformation.xml")
}

#-------------------------------
# Diagnostic Settings for APIM
# Sends logs and metrics to Log Analytics workspace
#-------------------------------
resource "azurerm_monitor_diagnostic_setting" "apim_diagnostic" {
  name                       = "apimDiagnosticSettings"
  target_resource_id         = module.apim.resource_id
  log_analytics_workspace_id = var.workspaceId

  enabled_log {
    category_group = "allLogs"
  }

  enabled_metric {
    category = "AllMetrics"
  }

  log_analytics_destination_type = "Dedicated"
}

#-------------------------------
# API-Level Application Insights Diagnostics
# Enables detailed request/response logging for each API
#-------------------------------
resource "azapi_resource" "api_appInsights_diagnostic" {
  for_each  = azurerm_api_management_api.apis
  type      = "Microsoft.ApiManagement/service/apis/diagnostics@2024-06-01-preview"
  name      = "applicationinsights"
  parent_id = "${module.apim.resource_id}/apis/${each.value.name}"

  body = {
    properties = {
      sampling = {
        samplingType = "fixed"
        percentage   = 100
      }
      alwaysLog               = "allErrors"
      verbosity               = "verbose"
      httpCorrelationProtocol = "W3C"
      metrics                 = true
      backend = {
        request  = { body = { bytes = 8192 }, headers = ["content-type", "accept", "origin"] }
        response = { body = { bytes = 8192 }, headers = ["content-type", "content-length", "origin"] }
      }
      frontend = {
        request  = { body = { bytes = 8192 }, headers = ["content-type", "accept", "origin"] }
        response = { body = { bytes = 8192 }, headers = ["content-type", "content-length", "origin"] }
      }
      loggerId = azapi_resource.appinsights_logger.id
    }
  }

  depends_on = [
    azapi_resource.appinsights_logger,
    azurerm_api_management_api.apis
  ]
}

#-------------------------------
# API-Level Azure Monitor Diagnostics (LLM APIs only)
# Enables LLM-specific logging for AI Foundry APIs
#-------------------------------
resource "azapi_resource" "api_law_diagnostic" {
  for_each = {
    for name, cfg in local.apim_apis :
    name => cfg
    if contains(["AIFoundryAzureAI", "AIFoundryOpenAI"], try(cfg.spec_type, "")) &&
    contains(keys(azurerm_api_management_api.apis), name)
  }

  type      = "Microsoft.ApiManagement/service/apis/diagnostics@2024-06-01-preview"
  name      = "azuremonitor"
  parent_id = "${module.apim.resource_id}/apis/${each.key}"

  body = {
    properties = {
      sampling = {
        samplingType = "fixed"
        percentage   = 100
      }
      alwaysLog = "allErrors"
      verbosity = "verbose"
      backend = {
        request  = { body = { bytes = 32 }, headers = [] }
        response = { body = { bytes = 32 }, headers = [] }
      }
      frontend = {
        request  = { body = { bytes = 32 }, headers = [] }
        response = { body = { bytes = 32 }, headers = [] }
      }
      # Enable LLM-specific logging for token tracking
      largeLanguageModel = {
        logs = "enabled"
      }
      loggerId = "${module.apim.resource_id}/loggers/azuremonitor"
    }
  }

  depends_on = [
    azapi_resource.appinsights_logger,
    azurerm_api_management_api.apis,
    azurerm_monitor_diagnostic_setting.apim_diagnostic
  ]
}

# Local file output for subscription cost configuration
resource "local_file" "subscription_costs" {
  filename = "${path.module}/../../references/lookups/subscription_cost_quota.json"
  content = jsonencode([
    for sub in var.apim_subscriptions_config : {
      Subscription     = azurerm_api_management_subscription.subscriptions[sub.name].subscription_id
      SubscriptionName = sub.displayName
      CostQuota        = try([for p in var.apim_products_config : p.usage_limits.cost_quota if p.name == sub.product][0], 0)
      Currency         = try([for p in var.apim_products_config : p.usage_limits.cost_currency if p.name == sub.product][0], "USD")
    }
  ])
}