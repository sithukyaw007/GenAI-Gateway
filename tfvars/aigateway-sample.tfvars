## Common
location                = "<LOCATION>"
environment             = "<ENVIRONMENT>"
application_name        = "<APPLICATION_NAME>"
resource_group_name_dns = "<DNS_RESOURCE_GROUP_NAME>"
subscription_id_dns     = "<DNS_SUBSCRIPTION_ID>"

## APIM
subscription_id_resources  = "<RESOURCES_SUBSCRIPTION_ID>"
subnet_id_apim             = "/subscriptions/<SUBSCRIPTION_ID>/resourceGroups/<NETWORK_RESOURCE_GROUP>/providers/Microsoft.Network/virtualNetworks/<VNET_NAME>/subnets/<APIM_SUBNET_NAME>"
subnet_id_private_endpoint = "/subscriptions/<SUBSCRIPTION_ID>/resourceGroups/<NETWORK_RESOURCE_GROUP>/providers/Microsoft.Network/virtualNetworks/<VNET_NAME>/subnets/<PE_SUBNET_NAME>"
apim_sku                   = "StandardV2_1"
apim_aad_app_client_id     = "<AAD_APP_CLIENT_ID>"
# -----------------------------
# Defaults for "Variables for AI Gateway"
# These values mirror the default values declared in variables.tf so
# the module behaves identically when using this tfvars file.
# Edit as required for your environment.
# -----------------------------

# APIM APIs configuration: list of API definitions (name, path, spec type, etc.)
# spec_type should match a key in modules/apim/local.tf -> local.api_spec_map
apim_api_config = [
  {
    name                             = "ai-inference-api"
    display_name                     = "AI Inference API"
    path                             = "inference/models"
    spec_type                        = "AIFoundryAzureAI"
    protocols                        = ["https"]
    service_url                      = "" # not used for AI Foundry
    subscription_required            = true
    subscription_key_parameter_names = { header = "api-key", query = "subscription-key" }
    revision                         = "1"
    version                          = ""
    version_set_name                 = ""
    backend_id                       = "inference-backend"
    backend_msi_auth = {
      enabled  = true
      resource = "https://cognitiveservices.azure.com"
    }
    usage_limits = {
      enabled            = true
      tokens_per_minute  = 500000
      token_quota        = 1000000
      token_quota_period = "Daily"
    }
    enableEntraIdAuth = true
    # Enable Content Safety policy fragment for this API
    content_safety = {
      enabled     = true
      output_type = "EightSeverityLevels" # or FourSeverityLevels
      thresholds = {
        SelfHarm = 5
        Hate     = 5
        Violence = 5
        Sexual   = 5
      }
      # Optionally list Content Safety blocklist IDs provisioned elsewhere
      blocklists = [
        {
          name    = "<BLOCKLIST_NAME>"
          isRegex = true
          pattern = "<BLOCKLIST_PATTERN>"
        }
      ] # Not supported in terraform currently
    }
  },
  {
    name                             = "compass-api"
    display_name                     = "Compass API"
    path                             = "compass"
    spec_type                        = "Compass"
    protocols                        = ["https"]
    service_url                      = ""
    subscription_required            = true
    subscription_key_parameter_names = { header = "api-key", query = "subscription-key" }
    revision                         = "1"
    version                          = ""
    version_set_name                 = ""
    backend_id                       = "compass-backend"
    backend_msi_auth = {
      enabled = false
    }
    usage_limits = {
      enabled            = true
      tokens_per_minute  = 500000
      token_quota        = 1000000
      token_quota_period = "Daily"
    }
    enableEntraIdAuth = false
    # Enable Content Safety policy fragment for this API
    content_safety = {
      enabled = false
    }
  },
  {
    name                             = "doc-intel-api"
    display_name                     = "Document Intelligence API"
    path                             = "documentintelligence"
    spec_type                        = "DocumentIntelligence"
    protocols                        = ["https"]
    service_url                      = ""
    subscription_required            = true
    subscription_key_parameter_names = { header = "api-key", query = "subscription-key" }
    revision                         = "1"
    version                          = ""
    version_set_name                 = ""
    backend_id                       = "doc-intel-backend"
    backend_msi_auth = {
      enabled  = true
      resource = "https://cognitiveservices.azure.com"
    }
    enableEntraIdAuth = true
  }
]

# APIM products configuration (supports multiple linked APIs via linked_apis)
apim_products_config = [
  {
    name              = "platinum"
    displayName       = "Platinum Product"
    linked_apis       = ["ai-inference-api", "doc-intel-api", "compass-api"]
    enableEntraIdAuth = false
    usage_limits = {
      enabled            = true
      tokens_per_minute  = 10000
      token_quota        = 100000
      token_quota_period = "Daily"
      cost_quota         = 400
      cost_currency      = "USD"
    }
  },
  {
    name              = "gold"
    displayName       = "Gold Product"
    linked_apis       = ["ai-inference-api", "doc-intel-api", "compass-api"]
    enableEntraIdAuth = true
    usage_limits = {
      enabled            = true
      tokens_per_minute  = 1000
      token_quota        = 20000
      token_quota_period = "Daily"
      cost_quota         = 200
      cost_currency      = "USD"
    }
  },
  {
    name              = "silver"
    displayName       = "Silver Product"
    linked_apis       = ["ai-inference-api", "doc-intel-api", "compass-api"]
    enableEntraIdAuth = true
    usage_limits = {
      enabled            = true
      tokens_per_minute  = 500
      token_quota        = 5000
      token_quota_period = "Daily"
      cost_quota         = 100
      cost_currency      = "USD"
    }
  }
]

# APIM subscriptions mapped to products
apim_subscriptions_config = [
  {
    name        = "platinum-sub1"
    displayName = "Platinum Subscription 1"
    product     = "platinum"
  },
  {
    name        = "gold-sub1"
    displayName = "Gold Subscription 1"
    product     = "gold"
  },
  {
    name        = "silver-sub1"
    displayName = "Silver Subscription 1"
    product     = "silver"
  },
  {
    name        = "silver-sub2"
    displayName = "Silver Subscription 2"
    product     = "silver"
  }
]

# APIM backends configuration (includes optional circuit breaker settings)
apim_backends_config = [
  # Example 1: Backend resolved via existing AI Foundry data source (no manual url, must exist)
  {
    name = "inference-backend"
    ai_foundry = {
      backend_type    = "AzureAI" # allowed: AzureAI | OpenAI | DocumentIntelligence
      subscription_id = "<SUBSCRIPTION_ID>"
      resource_group  = "<AI_RESOURCE_GROUP>"
      name            = "<AI_FOUNDRY_NAME>" # derived URL => https://<FOUNDRY_ENDPOINT>.services.ai.azure.com/models
    }
    protocol = "http"
  },
  {
    name = "doc-intel-backend"
    ai_foundry = {
      backend_type    = "DocumentIntelligence" # allowed: AzureAI | OpenAI | DocumentIntelligence
      subscription_id = "<SUBSCRIPTION_ID>"
      resource_group  = "<AI_RESOURCE_GROUP>"
      name            = "<AI_FOUNDRY_NAME>" # derived URL => https://<FOUNDRY_ENDPOINT>.services.ai.azure.com/models
    }
    protocol = "http"
  },
  {
    name     = "compass-backend"
    url      = "<COMPASS_BACKEND_URL>"
    protocol = "http"
  },
  # Example 2: Manual URL backend (no ai_foundry block)
  {
    name     = "manual-backend"
    url      = "<CUSTOM_BACKEND_URL>"
    protocol = "http"
  }
]
