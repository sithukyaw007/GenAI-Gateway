locals {

  #############################################################################
  # PRODUCT-API LINKING
  # Build relationships between APIM products and their associated APIs
  #############################################################################

  # Build a list of unique API names referenced by products
  # Used to ensure all required APIs exist before linking to products
  product_api_names = distinct(flatten([for p in var.apim_products_config : p.linked_apis]))

  # Map product/API link pairs for multi-API products
  # Creates a flattened map with composite key "product|api_name" for each link
  # Enables iteration over all product-API relationships in resources
  product_api_link_map = {
    for pair in flatten([
      for p in var.apim_products_config : [for api in p.linked_apis : {
        product  = p.name
        api_name = api
      }]
    ]) : "${pair.product}|${pair.api_name}" => pair
  }

  #############################################################################
  # API SPECIFICATION MAPPING
  # Maps API types to their OpenAPI specification files
  #############################################################################

  # Map known API names to spec files that exist in modules/apim/api_specs
  # Add or update entries here to point API names to their OpenAPI filenames
  # Each key represents a spec_type from apim_api_config
  api_spec_map = {
    "AIFoundryOpenAI"      = "AIFoundryOpenAI.json"
    "AIFoundryAzureAI"     = "AIFoundryAzureAI.json"
    "PassThrough"          = "PassThrough.json"
    "DocumentIntelligence" = "DocumentIntelligence.json"
    "Compass"              = "Compass.json"
  }

  # Resolve which spec file to use for each API
  # Falls back to PassThrough.json if spec_type is not found in api_spec_map
  spec_for_api = { for a in var.apim_api_config : a.name => lookup(local.api_spec_map, a.spec_type, "PassThrough.json") }

  #############################################################################
  # BACKEND CONFIGURATION
  # Process and normalize backend configurations for APIM
  #############################################################################

  # Normalized backends map keyed by backend name
  # Preserves original configuration for reference
  apim_backends_raw = { for b in var.apim_backends_config : b.name => b }

  # Preprocess backends with URL resolution:
  #   - If a manual url is provided, use it as-is
  #   - Else if ai_foundry block provided, construct canonical endpoint based on backend_type:
  #       - DocumentIntelligence: {endpoint}/documentintelligence/
  #       - Default (AzureAI and others): Replace cognitiveservices.azure.com with 
  #         services.ai.azure.com and append /models
  #   - Data source lookup retained for existence validation (not for URL value)
  processed_backends = {
    for k, b in local.apim_backends_raw : k => merge(b, {
      # URL construction uses data source name (if present) to force implicit dependency on lookup
      url = (
        # Priority 1: Use manually specified URL if provided
        try(b.url, null) != null ? b.url :
        # Priority 2: Construct URL from AI Foundry resource if specified
        try(b.ai_foundry.name, null) != null ?
        (
          # DocumentIntelligence backend type uses different endpoint format
          try(b.ai_foundry.backend_type, null) == "DocumentIntelligence" ?
          # Use raw endpoint + "/documentintelligence/" (no domain suffix replacement, no trim)
          format("%sdocumentintelligence/", data.azapi_resource.ai_foundry[k].output.properties.endpoint) :
          # Default (AzureAI and others): Replace suffix and append /models
          format(
            "%s/models",
            trimsuffix(
              replace(
                data.azapi_resource.ai_foundry[k].output.properties.endpoint,
                "cognitiveservices.azure.com",
                "services.ai.azure.com"
              ),
              "/"
            )
          )
        ) :
        # No URL could be determined
        null
      ),
      # Normalize protocol to lowercase, default to http if not specified
      protocol = lower(coalesce(try(b.protocol, null), "http")),
      # Track how the URL was resolved for debugging/logging purposes
      resolved_via = (
        try(b.url, null) != null ? "manual" :
        (
          try(b.ai_foundry.name, null) != null && try(data.azapi_resource.ai_foundry[k].output.properties.endpoint, null) != null
        ) ? "data_source" :
        try(b.ai_foundry.name, null) != null ? "constructed" :
        "unset"
      )
    })
  }

  #############################################################################
  # AI FOUNDRY DATA SOURCE CONFIGURATION
  # Prepare scope for looking up AI Foundry resources across subscriptions
  #############################################################################

  # Collect unique subscription IDs from AI Foundry backend configurations
  # Used to determine the scope for data source lookups
  ai_foundry_subscriptions = distinct([for b in var.apim_backends_config : b.ai_foundry.subscription_id if try(b.ai_foundry.subscription_id, null) != null])

  # Build the subscription scope for AI Foundry resource lookups
  # Uses the first subscription if multiple are specified (limitation)
  ai_foundry_lookup_scope = length(local.ai_foundry_subscriptions) > 0 ? "/subscriptions/${local.ai_foundry_subscriptions[0]}" : null

  #############################################################################
  # API CONFIGURATION
  # Normalize and filter API configurations
  #############################################################################

  # Normalized APIs map keyed by API name for easy lookup
  apim_apis = { for a in var.apim_api_config : a.name => a }

  # Version sets keyed by version_set_name for APIs that opt in
  api_version_sets = {
    for a in var.apim_api_config : a.version_set_name => a
    if length(trimspace(try(a.version_set_name, ""))) > 0
  }

  # Extract Document Intelligence API configuration (first match only)
  # Used for special handling of Document Intelligence specific resources
  document_intelligence_api = {
    for a in slice([
      for a in var.apim_api_config : a
      if a.spec_type == "DocumentIntelligence"
    ], 0, 1) : a.name => a
  }

  #############################################################################
  # NETWORK CONFIGURATION
  # Determine APIM virtual network settings based on SKU
  #############################################################################

  # Determine API Management virtual network type based on SKU
  # Premium SKU uses Internal VNet integration, others use External
  api_management_vnet_type = startswith(lower(var.skuName), "premium") ? "Internal" : "External"

  #############################################################################
  # CONTENT SAFETY BLOCKLISTS
  # Process content safety blocklist configurations for APIs
  #############################################################################

  # Flatten all blocklist entries across APIs
  # Includes api_name reference for traceability back to source API
  # Only processes APIs with content_safety enabled and non-empty blocklists
  api_blocklists_flat = flatten([
    for api in var.apim_api_config : (
      try(api.content_safety.enabled, false) && length(try(api.content_safety.blocklists, [])) > 0 ? [
        for bl in api.content_safety.blocklists : merge(bl, { api_name = api.name })
      ] : []
    )
  ])

  # Unique blocklists by name (first occurrence wins for description)
  # Filters out empty blocklist names
  # Provides default description if none specified
  distinct_blocklists = {
    for b in local.api_blocklists_flat : b.name => {
      name        = b.name
      description = coalesce(try(b.description, null), "Content Safety blocklist: ${b.name}")
    } if b.name != ""
  }

  # Blocklist items keyed uniquely by blocklist name + hash of pattern
  # Uses MD5 hash (first 8 chars) of pattern to ensure unique keys
  # Filters out items with null or empty patterns
  blocklist_items = {
    for b in local.api_blocklists_flat :
    format("%s-%s", b.name, substr(md5(coalesce(b.pattern, "NOPATTERN")), 0, 8)) => b
    if try(b.pattern, null) != null && b.pattern != ""
  }

}