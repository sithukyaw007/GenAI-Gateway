# GenAI Gateway Accelerator

[![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.6.3-623CE4?logo=terraform)](https://www.terraform.io/)
[![Azure](https://img.shields.io/badge/Azure-API%20Management-0078D4?logo=microsoftazure)](https://azure.microsoft.com/services/api-management/)
[![License](https://img.shields.io/badge/License-Apache%202.0-blue.svg)](LICENSE)

An enterprise-ready Terraform accelerator for deploying **Azure API Management (APIM)** as a unified AI Gateway. This solution provides centralized governance, security, monitoring, and cost management for Azure OpenAI, AI Foundry, and other AI services.

## 🌟 Features

- **Centralized AI Gateway** - Single entry point for all AI/ML API consumption
- **Azure AI Foundry Integration** - Native support for AI Foundry endpoints and models
- **Content Safety** - Built-in Azure AI Content Safety with configurable blocklists and severity thresholds
- **Token-Based Rate Limiting** - LLM-aware throttling with tokens-per-minute and quota controls
- **Cost Management (FinOps)** - Custom Log Analytics tables for pricing and quota tracking with workbooks
- **Enterprise Security** - Private endpoints, VNet integration, and Entra ID (Azure AD) authentication
- **Multi-tier Products** - Platinum/Gold/Silver subscription tiers with differentiated quotas
- **Comprehensive Monitoring** - Application Insights integration with custom metrics and dashboards
- **Azure Verified Modules** - Built on Microsoft's official Terraform modules for reliability

## 📐 Architecture

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                              Resource Groups                                 │
├─────────────────────────────────┬───────────────────────────────────────────┤
│       AI Hub Resource Group     │         Shared Resource Group             │
│  ┌────────────────────────────┐ │  ┌─────────────────────────────────────┐  │
│  │   Azure API Management     │ │  │      Log Analytics Workspace        │  │
│  │   (GenAI Gateway)          │ │  │  ┌─────────────────────────────────┐│  │
│  │   • Products & APIs        │ │  │  │ • PRICING_CL (Cost tracking)   ││  │
│  │   • Subscriptions          │ │  │  │ • SUBSCRIPTION_QUOTA_CL        ││  │
│  │   • Backends               │ │  │  └─────────────────────────────────┘│  │
│  │   • Policies               │ │  └─────────────────────────────────────┘  │
│  └────────────────────────────┘ │  ┌─────────────────────────────────────┐  │
│  ┌────────────────────────────┐ │  │      Application Insights           │  │
│  │   Azure Content Safety     │ │  │      (Custom Metrics Enabled)       │  │
│  │   • Blocklists             │ │  └─────────────────────────────────────┘  │
│  │   • Severity Thresholds    │ │  ┌─────────────────────────────────────┐  │
│  └────────────────────────────┘ │  │      Azure Workbooks                │  │
│  ┌────────────────────────────┐ │  │  • Cost Analysis                    │  │
│  │   Private Endpoints        │ │  │  • Azure OpenAI Insights            │  │
│  │   • APIM Gateway           │ │  │  • Alerts                           │  │
│  │   • Content Safety         │ │  └─────────────────────────────────────┘  │
│  └────────────────────────────┘ │  ┌─────────────────────────────────────┐  │
│  ┌────────────────────────────┐ │  │      Data Collection Rules          │  │
│  │   User Assigned Identity   │ │  │  • Pricing DCR                      │  │
│  │   (Backend Authentication) │ │  │  • Subscription Quota DCR           │  │
│  └────────────────────────────┘ │  └─────────────────────────────────────┘  │
└─────────────────────────────────┴───────────────────────────────────────────┘
                    │
             ┌────────────┴────────────┐
             ▼                         ▼
        ┌─────────────────────┐   ┌─────────────────────┐
        │  Azure AI Foundry   │   │  Azure OpenAI       │
        │  (Backend Services) │   │  (Backend Services) │
        └─────────────────────┘   └─────────────────────┘
```

## 📋 Prerequisites

### Required Tools

| Tool | Version | Purpose |
|------|---------|---------|
| [Terraform](https://www.terraform.io/downloads) | >= 1.6.3, < 2.0.0 | Infrastructure provisioning |
| [Azure CLI](https://docs.microsoft.com/cli/azure/install-azure-cli) | Latest | Azure authentication |
| [PowerShell](https://docs.microsoft.com/powershell/scripting/install/installing-powershell) | >= 7.0 | Utility scripts execution |

### Azure Requirements

1. **Azure Subscription(s)** with the following resource providers registered:
   - `Microsoft.ApiManagement`
   - `Microsoft.CognitiveServices`
   - `Microsoft.OperationalInsights`
   - `Microsoft.Insights`
   - `Microsoft.Network`

2. **Pre-existing Network Infrastructure**:
   - Virtual Network with at least two subnets:
   - **APIM Subnet** - Delegated to `Microsoft.Web/serverFarms` for VNet integration
   - **Private Endpoint Subnet** - For private connectivity

3. **Private DNS Zones** (in the same or different subscription):
   - `privatelink.azure-api.net` - For API Management
   - `privatelink.cognitiveservices.azure.com` - For Cognitive Services

4. **Azure AD App Registration** (optional for Entra ID authentication):
   - Create an Azure AD App Registration manually before deployment
   - Use the `ManagedIdentityAppRoleAssignment.ps1` script to configure App Roles for APIM products (see below)

5. **Permissions**:
   - Contributor access on the target subscription
   - Network Contributor for VNet/subnet operations
   - Private DNS Zone Contributor for DNS zone linking

### Entra ID App Registration Setup

If you plan to use Entra ID authentication for your APIM products, you must configure an Azure AD App Registration with appropriate App Roles. Use the provided PowerShell script:

```powershell
# Navigate to the scripts directory
cd references/scripts

# Run the script with your product configuration
.\ManagedIdentityAppRoleAssignment.ps1 -AppRegistrationName "Your App Registration Name" `
  -Products @{
    "Platinum" = @("managed-identity-object-id-1", "managed-identity-object-id-2")
    "Gold" = "managed-identity-object-id-3"
    "Silver" = ""
  } -Verbose
```

**Script Parameters:**
| Parameter | Description |
|-----------|-------------|
| `-AppRegistrationName` | Display name of the existing AAD application |
| `-Products` | Hashtable mapping APIM product names to managed identity service principal object IDs |
| `-SkipLogin` | Skip Azure login if already authenticated |

**What the script does:**
- Ensures App Roles exist for each product (e.g., `Product.Platinum.all`)
- Uses deterministic GUIDs for role IDs (idempotent execution)
- Assigns roles to specified managed identities
- Outputs the `app_client_id` value needed for Terraform configuration

### Backend Services (Optional)

- **Azure AI Foundry** project with deployed models
- **Azure OpenAI Service** with model deployments
- **Azure Document Intelligence** resource

## 🚀 Getting Started

### 1. Clone the Repository

```bash
git clone https://github.com/akhilthomas011/GenAI-Gateway-Accelerator.git
cd GenAI-Gateway-Accelerator
```

### 2. Authenticate to Azure

```bash
az login
az account set --subscription "<your-subscription-id>"
```

### 3. Configure Variables

Create a `.tfvars` file (or copy from `tfvars/aigateway-dev.tfvars`):

```hcl
# Common Configuration
location                = "eastus"
environment             = "dev"
application_name        = "aigateway"

# DNS Configuration (existing Private DNS Zones)
resource_group_name_dns = "rg-dns-prod"
subscription_id_dns     = "<dns-subscription-id>"

# Resource Deployment
subscription_id_resources  = "<target-subscription-id>"
subnet_id_apim             = "/subscriptions/.../subnets/apim-subnet"
subnet_id_private_endpoint = "/subscriptions/.../subnets/pe-subnet"

# APIM Configuration
apim_sku               = "StandardV2_1"  # Options: Developer_1, StandardV2_1, Premium_1
apim_aad_app_client_id = ""              # Optional: Entra ID App Client ID

# API, Products, Subscriptions, and Backends Configuration
# See Configuration section below for detailed examples
```

### 4. Initialize and Deploy

```bash
# Initialize Terraform
terraform init

# Review the execution plan
terraform plan -var-file="tfvars/<your-config>.tfvars"

# Apply the configuration
terraform apply -var-file="tfvars/<your-config>.tfvars"
```

### 5. (Optional) Configure Remote State

Uncomment and configure the backend block in `provider.tf`:

```hcl
backend "azurerm" {
  resource_group_name  = "tfstate-rg"
  storage_account_name = "tfstatestorage"
  container_name       = "tfstate"
  key                  = "genai-gateway.tfstate"
  use_azuread_auth     = true
}
```

## 📦 Post-Deployment Steps

After the Terraform deployment completes, configure the FinOps data by running the provided PowerShell scripts.

### Update Pricing Data

Upload model pricing information to the Log Analytics `PRICING_CL` table:

```powershell
cd references/scripts

.\updatePricing.ps1 `
  -PriceFile "../lookups/pricing.json" `
  -DCREndpoint "https://<dcr-endpoint>.ingest.monitor.azure.com" `
  -DCRImmutableId "<dcr-immutable-id>" `
  -StreamName "Custom-Json-PRICING_CL"
```

**Parameters:**
| Parameter | Description |
|-----------|-------------|
| `-PriceFile` | Path to the pricing JSON file (default: `../lookups/pricing.json`) |
| `-DCREndpoint` | Data Collection Rule endpoint URL (from Terraform outputs) |
| `-DCRImmutableId` | Immutable ID of the Data Collection Rule |
| `-StreamName` | Log Analytics stream name (default: `Custom-Json-PRICING_CL`) |

**Pricing JSON format:**
```json
[
  {
  "id": "gpt-4o",
  "model": "gpt-4o",
  "deploymentName": "gpt-4o-deployment",
  "CostPerInputUnit": 0.005,
  "CostPerOutputUnit": 0.015,
  "unitOfMeasure": 1000,
  "FixedCost": 0,
  "Currency": "USD",
  "CalculationMethod": "token",
  "region": "eastus"
  }
]
```

### Update Cost Quota Data

Upload subscription cost quota information to the Log Analytics `SUBSCRIPTION_QUOTA_CL` table:

```powershell
cd references/scripts

.\updateCostQuota.ps1 `
  -PriceFile "../lookups/costQuota.json" `
  -DCREndpoint "https://<dcr-endpoint>.ingest.monitor.azure.com" `
  -DCRImmutableId "<dcr-immutable-id>" `
  -StreamName "Custom-Json-SUBSCRIPTION_QUOTA_CL"
```

**Parameters:**
| Parameter | Description |
|-----------|-------------|
| `-PriceFile` | Path to the cost quota JSON file (default: `../lookups/costQuota.json`) |
| `-DCREndpoint` | Data Collection Rule endpoint URL (from Terraform outputs) |
| `-DCRImmutableId` | Immutable ID of the Data Collection Rule |
| `-StreamName` | Log Analytics stream name (default: `Custom-Json-SUBSCRIPTION_QUOTA_CL`) |

**Cost Quota JSON format:**
```json
[
  {
  "Subscription": "app-team-1",
  "CostQuota": 500,
  "Currency": "USD"
  }
]
```

> **Note:** These scripts use Azure Managed Identity for authentication. Run them from an Azure VM or environment with appropriate managed identity permissions to write to Log Analytics.

## ⚙️ Configuration

### API Configuration

Define your APIs with backend connections, authentication, and policies:

```hcl
apim_api_config = [
  {
  name                  = "ai-inference-api"
  display_name          = "AI Inference API"
  path                  = "inference/models"
  spec_type             = "AIFoundryAzureAI"  # See supported spec types below
  protocols             = ["https"]
  subscription_required = true
  backend_id            = "inference-backend"
  revision              = "1"
  
  # Managed Identity authentication to backend
  backend_msi_auth = {
    enabled  = true
    resource = "https://cognitiveservices.azure.com"
  }
  
  # Token-based rate limiting
  usage_limits = {
    enabled            = true
    tokens_per_minute  = 500000
    token_quota        = 1000000
    token_quota_period = "Daily"  # Daily | Weekly | Monthly | Yearly
  }
  
  # Content Safety moderation
  content_safety = {
    enabled     = true
    output_type = "EightSeverityLevels"
    thresholds = {
    SelfHarm = 5
    Hate     = 5
    Violence = 5
    Sexual   = 5
    }
    blocklists = [
    { name = "pii-blocklist", pattern = "^\\d{3}-\\d{2}-\\d{4}$", isRegex = true }
    ]
  }
  }
]

> Note: `backend_msi_auth.enabled` defaults to `true` if omitted. Set it to `false` per API to disable managed identity auth.
```

**Supported API Spec Types:**
| Spec Type | Description |
|-----------|-------------|
| `AIFoundryOpenAI` | Azure AI Foundry with OpenAI-compatible API |
| `AIFoundryAzureAI` | Azure AI Foundry with Azure AI API |
| `DocumentIntelligence` | Azure Document Intelligence API |
| `Compass` | Custom Compass API |
| `PassThrough` | Generic pass-through API |

### Product Configuration

Group APIs into products with access control and quotas:

```hcl
apim_products_config = [
  {
  name              = "platinum"
  displayName       = "Platinum Tier"
  linked_apis       = ["ai-inference-api", "doc-intel-api"]
  enableEntraIdAuth = false
  
  usage_limits = {
    enabled            = true
    tokens_per_minute  = 100000
    token_quota        = 1000000
    token_quota_period = "Daily"
    cost_quota         = 500  # USD
  }
  }
]

> Note: `enableEntraIdAuth` defaults to `true` if omitted. Set it to `false` per product to disable Entra ID auth.
```

### Backend Configuration

Define backend services (Azure AI Foundry or direct URLs):

```hcl
apim_backends_config = [
  # AI Foundry Backend
  {
  name = "inference-backend"
  ai_foundry = {
    backend_type    = "AzureAI"
    subscription_id = "<subscription-id>"
    resource_group  = "rg-ai-foundry"
    name            = "ai-foundry-project"
  }
  },
  # Direct URL Backend
  {
  name     = "custom-backend"
  url      = "https://my-custom-service.example.com"
  protocol = "http"
  }
]
```

### Subscription Configuration

Create subscriptions linked to products:

```hcl
apim_subscriptions_config = [
  { name = "app-team-1", displayName = "Application Team 1", product = "platinum" },
  { name = "app-team-2", displayName = "Application Team 2", product = "gold" }
]
```

## 📁 Project Structure

```
GenAI-Gateway-Accelerator/
├── main.tf                 # Root module - orchestrates resource creation
├── variables.tf            # Input variable definitions
├── outputs.tf              # Output value definitions
├── locals.tf               # Local value computations
├── provider.tf             # Provider configuration and versions
├── data.tf                 # Data source definitions
├── modules/
│   ├── apim/               # API Management module
│   │   ├── apim.tf         # APIM instance, products, APIs, subscriptions
│   │   ├── content-safety.tf  # Azure Content Safety integration
│   │   ├── local.tf        # Module-specific locals
│   │   ├── api_specs/      # OpenAPI specification files
│   │   │   ├── AIFoundryAzureAI.json
│   │   │   ├── AIFoundryOpenAI.json
│   │   │   ├── DocumentIntelligence.json
│   │   │   └── ...
│   │   └── policies/       # APIM policy fragments
│   ├── shared/             # Shared infrastructure module
│   │   ├── azmon.tf        # Log Analytics & Application Insights
│   │   ├── finops.tf       # FinOps tables and DCRs
│   │   └── workbooks/      # Azure Monitor workbooks
│   │       ├── cost-analysis.json
│   │       ├── azure-openai-insights.json
│   │       └── alerts.json
│   └── private_endpoint/   # Private endpoint module
├── tfvars/                 # Environment-specific variable files
│   └── aigateway-dev.tfvars
└── references/
  ├── lookups/            # Reference data (pricing.json, costQuota.json)
  └── scripts/            # Utility PowerShell scripts
    ├── ManagedIdentityAppRoleAssignment.ps1  # Entra ID App Role setup
    ├── updatePricing.ps1                      # Upload pricing data
    └── updateCostQuota.ps1                    # Upload cost quota data
```

## 📊 Outputs

| Output | Description |
|--------|-------------|
| `apimName` | Name of the deployed API Management instance |
| `backendUrl` | APIM gateway endpoint URL |
| `subscription_ids` | Map of subscription names to their APIM subscription IDs |

## 🔐 Security Considerations

- **Private Endpoints** - APIM and Content Safety are accessed via private endpoints only
- **Public Network Access** - Automatically disabled after private endpoint creation
- **Managed Identity** - User-assigned identity for secure backend authentication
- **Entra ID Authentication** - Optional JWT validation at product level with role-based access
- **Content Safety** - AI-powered content moderation with configurable severity thresholds

## 💰 FinOps & Cost Management

The accelerator includes built-in FinOps capabilities:

1. **Custom Log Analytics Tables**:
   - `PRICING_CL` - Stores model pricing data (input/output costs per token)
   - `SUBSCRIPTION_QUOTA_CL` - Tracks subscription cost quotas

2. **Data Collection Rules** - Enable automated data ingestion

3. **Workbooks**:
   - **Cost Analysis** - Visualize spend by subscription, product, and model
   - **Azure OpenAI Insights** - Token usage and latency metrics
   - **Alerts** - Proactive notifications for quota thresholds

4. **Utility Scripts**:
   - `updatePricing.ps1` - Update model pricing data
   - `updateCostQuota.ps1` - Manage subscription quotas

## 🛠️ Customization

### Adding New API Specifications

1. Add your OpenAPI spec file to `modules/apim/api_specs/`
2. Update `local.tf` in the APIM module to map the spec type:

```hcl
api_spec_map = {
  "MyCustomAPI" = "MyCustomAPI.json"
  # ... existing entries
}
```

### Extending Policies

Policy fragments are located in `modules/apim/policies/fragments/`. Add custom policies following APIM policy syntax.

## 🧹 Cleanup

To destroy all resources:

```bash
terraform destroy -var-file="tfvars/<your-config>.tfvars"
```

## 🤝 Contributing

Contributions are welcome! Please:

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

## 📄 License

This project is licensed under the Apache License 2.0 - see the [LICENSE](LICENSE) file for details.

## 📚 Resources

- [Azure API Management Documentation](https://docs.microsoft.com/azure/api-management/)
- [Azure AI Foundry Documentation](https://learn.microsoft.com/azure/ai-studio/)
- [Azure Content Safety Documentation](https://learn.microsoft.com/azure/ai-services/content-safety/)
- [Terraform Azure Provider Documentation](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs)
- [Azure Verified Modules](https://azure.github.io/Azure-Verified-Modules/)

