###############################
# Common variables
###############################

variable "location" {
  description = "The name of the location to provision the resources to"
  type        = string
}

variable "environment" {
  type        = string
  description = "Environment where resource to be deployed"
}

variable "application_name" {
  type        = string
  description = "Name of application project shortcode"
}

# DNS zone variables - used for private endpoint DNS registration
variable "resource_group_name_dns" {
  description = "The name of the existing resource group where the Private DNS Zones have been created"
  type        = string
}

variable "subscription_id_dns" {
  description = "The subscription id where the Private DNS Zones are located"
  type        = string
}

###############################
# Variables for APIM
###############################

variable "subscription_id_resources" {
  description = "The subscription id where the resources will be deployed"
  type        = string
}

# Network integration - APIM requires a delegated subnet for VNet integration
variable "subnet_id_apim" {
  description = "The resource id of the subnet that will be used to deploy APIM to. Delegated to WebApp/ServerFarms"
  type        = string
}

variable "subnet_id_private_endpoint" {
  description = "The resource id of the subnet that will be used to deploy Private Endpoints to"
  type        = string
}

# SKU format: {Tier}_{Capacity} - e.g., StandardV2_1 means Standard V2 tier with 1 unit
variable "apim_sku" {
  description = "The pricing tier for the API Management Service"
  type        = string
  default     = "StandardV2_1"
}

# Optional: Required only when using Entra ID (Azure AD) authentication for APIs
variable "apim_aad_app_client_id" {
  description = "The client ID of the AAD application used for APIM Entra ID authentication"
  type        = string
  default     = ""
}


###############################
# Variables for AI Gateway
###############################

# API configuration - defines the structure and behavior of each API in APIM
variable "apim_api_config" {
  description = "Configuration for APIM APIs"
  type = list(object({
    name                  = string
    display_name          = string
    path                  = string
    spec_type             = string       # OpenAPI spec type (e.g., swagger, openapi)
    protocols             = list(string) # Supported protocols: http, https
    service_url           = string
    subscription_required = bool

    # Custom parameter names for API key authentication
    subscription_key_parameter_names = optional(object({
      header = string
      query  = string
    }))

    revision         = string
    version          = string
    version_set_name = string
    backend_id       = string

    # Managed Identity authentication to backend services
    backend_msi_auth = optional(object({
      enabled  = optional(bool, true)
      resource = optional(string) # Resource URI for the managed identity token
    }))

    # Rate limiting and quota configuration
    usage_limits = optional(object({
      enabled            = bool
      tokens_per_minute  = optional(number) # Token-based rate limiting
      token_quota        = optional(number) # Maximum tokens allowed in period
      token_quota_period = optional(string) # Daily | Weekly | Monthly | Yearly
    }))

    # Azure AI Content Safety integration for content moderation
    content_safety = optional(object({
      enabled     = bool
      output_type = optional(string, "EightSeverityLevels") # FourSeverityLevels | EightSeverityLevels

      # Severity thresholds (0-7 for EightSeverityLevels, 0-3 for FourSeverityLevels)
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
      })), [])
    }))
  }))
}

# Product configuration - groups APIs together for subscription and access control
variable "apim_products_config" {
  description = "Configuration for APIM products"
  type = list(object({
    name              = string
    displayName       = string
    linked_apis       = list(string)          # List of API names to include in this product
    enableEntraIdAuth = optional(bool, true) # Enable Azure AD authentication

    # Product-level usage limits and quotas
    usage_limits = optional(object({
      enabled            = bool
      tokens_per_minute  = optional(number)
      token_quota        = optional(number)
      token_quota_period = optional(string)
      cost_quota         = optional(number) # Cost-based quota limit
      cost_currency      = optional(string, "USD") # Currency for cost_quota
    }))
  }))
}

# Subscription configuration - maps subscriptions to products for API access
variable "apim_subscriptions_config" {
  description = "Configuration for APIM subscriptions mapped to products"
  type = list(object({
    name        = string
    displayName = string
    product     = string # Name of the product this subscription is linked to
  }))
}

# Backend configuration - defines the backend services that APIs connect to
variable "apim_backends_config" {
  description = "Configuration for APIM backends"
  type = list(object({
    name = string
    url  = optional(string) # Direct URL to backend service

    # Azure AI Foundry integration - mutually exclusive with 'url'
    ai_foundry = optional(object({
      backend_type    = string
      subscription_id = string
      resource_group  = string
      name            = string
    }))

    protocol    = optional(string, "http") # Allowed: http | soap
    description = optional(string)
  }))

  # Validation: Each backend must have exactly one of 'url' or 'ai_foundry', not both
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
}