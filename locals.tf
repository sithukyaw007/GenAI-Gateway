locals {
  # Uncomment to generate a GUID format from the AI Foundry project internal ID
  ## project_id_guid = "${substr(azapi_resource.ai_foundry_project.output.properties.internalId, 0, 8)}-${substr(azapi_resource.ai_foundry_project.output.properties.internalId, 8, 4)}-${substr(azapi_resource.ai_foundry_project.output.properties.internalId, 12, 4)}-${substr(azapi_resource.ai_foundry_project.output.properties.internalId, 16, 4)}-${substr(azapi_resource.ai_foundry_project.output.properties.internalId, 20, 12)}"

  # Normalize environment name to lowercase for consistent naming
  environment = lower(var.environment)

  # Standard tags applied to all resources for governance and cost management
  tags = {
    Environment         = var.environment
    ApplicationName     = var.application_name
    DataClassification  = "Business"
    BusinessCriticality = "High"
    BusinessUnit        = "ArtificialIntelligence"
    DeployedBy          = "Terraform"
  }

  # Normalize location to lowercase
  location = lower(var.location)

  # Mapping of Azure region names to short codes for resource naming
  location_shortcode_map = {
    "australiacentral"   = "auc"
    "australiacentral2"  = "auc2"
    "australiaeast"      = "aue"
    "australiasoutheast" = "ause"
    "brazilsouth"        = "brs"
    "brazilsoutheast"    = "brse"
    "canadacentral"      = "cac"
    "canadaeast"         = "cae"
    "centralindia"       = "inc"
    "centralus"          = "cus"
    "eastasia"           = "ea"
    "eastus"             = "eus"
    "eastus2"            = "eus2"
    "francecentral"      = "frc"
    "francesouth"        = "frs"
    "germanynorth"       = "gn"
    "germanywestcentral" = "gwc"
    "israelcentral"      = "ilc"
    "italynorth"         = "itn"
    "japaneast"          = "jpe"
    "japanwest"          = "jpw"
    "jioindiacentral"    = "jic"
    "jioindiawest"       = "jiw"
    "koreacentral"       = "krc"
    "koreasouth"         = "krs"
    "mexicocentral"      = "mxc"
    "northcentralus"     = "ncus"
    "northeurope"        = "neu"
    "norwayeast"         = "noe"
    "norwaywest"         = "now"
    "polandcentral"      = "plc"
    "qatarcentral"       = "qac"
    "southafricanorth"   = "san"
    "southafricawest"    = "saw"
    "southcentralus"     = "scus"
    "southeastasia"      = "sea"
    "southindia"         = "ins"
    "spaincentral"       = "spc"
    "swedencentral"      = "swc"
    "switzerlandnorth"   = "szn"
    "switzerlandwest"    = "szw"
    "uaecentral"         = "uac"
    "uaenorth"           = "uan"
    "uksouth"            = "uks"
    "ukwest"             = "ukw"
    "westcentralus"      = "wcus"
    "westeurope"         = "weu"
    "westindia"          = "inw"
    "westus"             = "wus"
    "westus2"            = "wus2"
    "westus3"            = "wus3"
  }

  # Lookup shortcode from map, fallback to first 4 characters of location if not found
  location_shortcode = lookup(local.location_shortcode_map, var.location, substr(local.location, 0, 4))

  # Private DNS zone names for Azure Private Link endpoints
  private_dns_zones = {
    "apim"      = "privatelink.azure-api.net"               # API Management private link
    "cognitive" = "privatelink.cognitiveservices.azure.com" # Cognitive Services private link
  }

  # Resource IDs for private DNS zones (referenced from data sources)
  private_dns_zone_ids = {
    "apim"      = data.azurerm_private_dns_zone.apim_private_dns_zone.id
    "cognitive" = data.azurerm_private_dns_zone.cognitive_private_dns_zone.id
  }

}
