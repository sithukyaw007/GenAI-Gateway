#-------------------------------
# Generic variables
#-------------------------------

variable "location" {
  type        = string
  description = "The Azure location in which the deployment is happening"
}

variable "location_shortcode" {
  type        = string
  description = "The Azure location shortcode for naming convention"
}

variable "application_name" {
  type        = string
  description = "The name of the application"
}

variable "environment" {
  type        = string
  description = "Environment"
}

variable "resourceGroupName" {
  type        = string
  description = "The name of the resource group"
}

#-------------------------------
# APIM specific variables
#-------------------------------

variable "skuName" {
  description = "String consisting of two parts separated by an underscore(_). The first part is the name, valid values include: Consumption, Developer, Basic, Standard and Premium. The second part is the capacity (e.g. the number of deployed units of the sku), which must be a positive integer (e.g. Developer_1)"
  type        = string
}

variable "apimSubnetId" {
  description = "The subnet id of the apim instance"
  type        = string
}

variable "privateEndpointSubnetId" {
  description = "The subnet id of the private endpoint"
  type        = string
}

#-------------------------------
# Monitoring and logging variables
#-------------------------------

variable "workspaceId" {
  type        = string
  description = "The workspace id of the log analytics workspace"
}

variable "appInsightsId" {
  type        = string
  description = "The App Insights resource ID"
}

variable "instrumentationKey" {
  type        = string
  description = "App insights instrumentation key"
  sensitive   = true
}

#-------------------------------
# Resource group and authentication variables
#-------------------------------

variable "sharedResourceGroupName" {
  type        = string
  description = "The name of the shared resource group"
}

variable "apim_aad_app_client_id" {
  description = "The client ID of the AAD application used for APIM Entra ID authentication"
  type        = string
  default     = ""
}

variable "tags" {
  type        = map(string)
  description = "A map of tags to assign to the resources"
}

#-------------------------------
# APIM API configuration
# Defines the structure for APIs to be created in APIM
#-------------------------------

variable "apim_api_config" {
  description = "Configuration for APIM APIs"
  type = list(object({
    # Basic API identification
    name         = string # Internal API name (used by products to reference via api_name)
    display_name = string # Friendly name displayed in the portal
    path         = string # Public base path for the API

    # API specification type - determines the OpenAPI spec to use
    # Supported types: AIFoundryAzureAI, AIFoundryOpenAI, PassThrough, DocumentIntelligence, Compass
    spec_type = string

    # API access configuration
    protocols             = list(string) # e.g. ["https"]
    service_url           = string       # Backend service URL (omit or set "" for mocked/operation-level backends)
    subscription_required = bool         # Whether a subscription key is required

    # Optional custom subscription key parameter names
    subscription_key_parameter_names = optional(object({
      header = string
      query  = string
    }))

    # Versioning configuration
    revision         = string # API revision label
    version          = string # Optional semantic or business version ("" if unused)
    version_set_name = string # Name of version set ("" if unused)

    # Backend configuration
    backend_id = string # ID of the backend service to use

    # Managed identity authentication for backend calls
    backend_msi_auth = optional(object({
      enabled  = optional(bool, true)
      resource = optional(string) # Resource URI for the managed identity token
    }))

    # Usage limits for rate limiting and quota management
    usage_limits = optional(object({
      enabled            = bool
      tokens_per_minute  = optional(number)
      token_quota        = optional(number)
      token_quota_period = optional(string) # Daily | Weekly | Monthly | Yearly
    }))

    # Content safety configuration for AI content moderation
    content_safety = optional(object({
      enabled     = bool
      output_type = optional(string) # EightSeverityLevels | FourSeverityLevels

      # Threshold values for different content categories (0-6 for EightSeverityLevels, 0-4 for FourSeverityLevels)
      thresholds = optional(object({
        SelfHarm = optional(number)
        Hate     = optional(number)
        Violence = optional(number)
        Sexual   = optional(number)
      }))

      # Custom blocklists for content filtering
      blocklists = optional(list(object({
        name        = string
        pattern     = optional(string)
        isRegex     = optional(bool, false)
        description = optional(string)
      })))
    }))
  }))
  default = []

  # Validate spec_type values
  validation {
    condition = alltrue([
      for api in var.apim_api_config :
      contains(["AIFoundryAzureAI", "AIFoundryOpenAI", "PassThrough", "DocumentIntelligence", "Compass"], api.spec_type)
    ])
    error_message = "Invalid spec_type. Allowed values: AIFoundryAzureAI, AIFoundryOpenAI, PassThrough, DocumentIntelligence, Compass."
  }

  # Validate content_safety.output_type when content safety is enabled
  validation {
    condition = alltrue([
      for api in var.apim_api_config :
      (
        # Pass validation if content_safety not enabled; enforce list only when enabled
        try(api.content_safety.enabled, false) == false
        ||
        contains(
          ["EightSeverityLevels", "FourSeverityLevels"],
          try(api.content_safety.output_type, "")
        )
      )
    ])
    error_message = "Invalid content_safety.output_type when content_safety.enabled is true. Allowed values: EightSeverityLevels, FourSeverityLevels."
  }
}

#-------------------------------
# APIM Products configuration
# Products group APIs and control access/usage policies
#-------------------------------

variable "apim_products_config" {
  description = "Configuration for APIM products passed from root module. usage_limits block controls optional rate/quota policies."
  type = list(object({
    name              = string
    displayName       = string
    linked_apis       = list(string)          # List of API names to link to this product
    enableEntraIdAuth = optional(bool, true) # Enable Entra ID authentication for this product

    # Usage limits for product-level rate limiting and quota management
    usage_limits = optional(object({
      enabled            = bool
      tokens_per_minute  = optional(number)
      token_quota        = optional(number)
      token_quota_period = optional(string) # Daily | Weekly | Monthly | Yearly
      cost_quota         = optional(number)
      cost_currency      = optional(string, "USD")
    }))
  }))
  default = []
}

#-------------------------------
# APIM Subscriptions configuration
# Subscriptions provide access keys to products
#-------------------------------

variable "apim_subscriptions_config" {
  description = "Configuration for APIM subscriptions mapped to products passed from root module"
  type = list(object({
    name        = string
    displayName = string
    product     = string # Name of the product this subscription is for
  }))
  default = []
}

#-------------------------------
# APIM Backends configuration
# Defines backend services that APIs can route to
#-------------------------------

variable "apim_backends_config" {
  description = "Configuration for APIM backends"
  type = list(object({
    name = string

    # Backend URL configuration - specify either url OR ai_foundry, not both
    url = optional(string) # Direct URL to the backend service

    # AI Foundry backend configuration - module will resolve endpoint automatically
    ai_foundry = optional(object({
      backend_type    = string # AzureAI | OpenAI | DocumentIntelligence
      subscription_id = string
      resource_group  = string
      name            = string
    }))

    protocol    = optional(string, "http") # Allowed: http | soap
    description = optional(string)

    # Circuit breaker configuration for resilience
    circuit_breaker = optional(object({
      enabled                   = bool
      failure_threshold         = number # Number of failures before circuit opens
      sampling_duration_seconds = number # Time window for counting failures
      minimum_requests          = number # Minimum requests before circuit breaker activates
      break_duration_seconds    = number # How long circuit stays open
    }))
  }))
  default = []

  # Validate that exactly one of url or ai_foundry is specified, and protocol is valid
  validation {
    condition = alltrue([
      for b in var.apim_backends_config : (
        (try(b.url, null) != null || try(b.ai_foundry, null) != null) &&
        !(try(b.url, null) != null && try(b.ai_foundry, null) != null) &&
        contains(["http", "soap"], lower(try(b.protocol, "http")))
      )
    ])
    error_message = "Each backend must specify exactly one of 'url' or 'ai_foundry' and protocol must be 'http' or 'soap'."
  }

  # Validate ai_foundry.backend_type values
  validation {
    condition = alltrue([
      for b in var.apim_backends_config :
      (
        try(b.ai_foundry, null) == null ||
        contains(["AzureAI", "OpenAI", "DocumentIntelligence"], try(b.ai_foundry.backend_type, ""))
      )
    ])
    error_message = "Invalid ai_foundry.backend_type. Allowed values: AzureAI, OpenAI, DocumentIntelligence."
  }
}

#-------------------------------
# Private DNS zone configuration
#-------------------------------

variable "private_dns_zone_ids" {
  type        = map(string)
  description = "A map of the IDs of the APIM private DNS zones"
}
