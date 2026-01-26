param(
    [string]$PriceFile = '../lookups/pricing.json',
    [string]$DCREndpoint = 'https://{DCR_Name}.logs.z1.ingest.monitor.azure.com',
    [string]$DCRImmutableId = 'DCR_Immutable_Id_Here',
    [string]$StreamName = 'Custom-Json-PRICING_CL'
)

# Resolve the price file path relative to the script location
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$resolvedPriceFile = Join-Path $scriptDir $PriceFile | Resolve-Path -ErrorAction SilentlyContinue

if (-not $resolvedPriceFile) {
    # Try resolving as absolute path if provided
    if (Test-Path -LiteralPath $PriceFile) {
        $resolvedPriceFile = $PriceFile
    }
}

Write-Host "Using pricing file path: $resolvedPriceFile"
$fileItems = $null
if ($resolvedPriceFile -and (Test-Path -LiteralPath $resolvedPriceFile)) {
    Write-Host "Reading local pricing file: $resolvedPriceFile"
    try {
        $json = Get-Content -Raw -Path $resolvedPriceFile | ConvertFrom-Json
        if ($json) { 
            $fileItems = $json 
            Write-Host "Successfully loaded $($fileItems.Count) pricing items from file."
        }
        else { 
            Write-Warning "Local file is empty or invalid." 
        }
    }
    catch { Write-Warning "Failed to parse $resolvedPriceFile : $($_.Exception.Message)" }
}
else {
    Write-Error "Pricing file not found at path: $PriceFile (resolved: $resolvedPriceFile)"
    return
}

if (-not $fileItems) {
    Write-Error "No pricing data available from file. Aborting."
    return
}

# Acquire access token for Azure Monitor ingestion
Write-Host "Acquiring access token for Azure Monitor..."
$resource = "https://monitor.azure.com/"
try {
    $tokenResponse = Invoke-RestMethod -Method GET -Headers @{Metadata = "true" } -Uri "http://169.254.169.254/metadata/identity/oauth2/token?api-version=2018-02-01&resource=$resource"
    $token = $tokenResponse.access_token
    Write-Host "Successfully acquired access token."
}
catch {
    Write-Error "Failed to acquire access token: $($_.Exception.Message)"
    return
}

# Prepare data for ingestion
$uploadData = @()
foreach ($item in $fileItems) {
    $record = @{
        TimeGenerated     = (Get-Date).ToUniversalTime().ToString("o")
        Id                = $item.id
        Model             = $item.model
        DeploymentName    = $item.deploymentName
        CostPerInputUnit  = [double]$item.CostPerInputUnit
        CostPerOutputUnit = [double]$item.CostPerOutputUnit
        UnitOfMeasure     = [int]$item.unitOfMeasure
        FixedCost         = [double]$item.FixedCost
        Currency          = $item.Currency
        CalculationMethod = $item.CalculationMethod
        Region            = $item.region
    }
    $uploadData += $record
}

Write-Host "Prepared $($uploadData.Count) records for ingestion."

# Convert to JSON
$payload = $uploadData | ConvertTo-Json -Depth 5
if ($uploadData.Count -eq 1) {
    # Ensure single item is wrapped in array
    $payload = "[$payload]"
}

# Upload to Log Analytics via DCR
$headers = @{
    "Authorization" = "Bearer $token"
    "Content-Type"  = "application/json"
}

$ingestUrl = "$DCREndpoint/dataCollectionRules/$DCRImmutableId/streams/$StreamName`?api-version=2023-01-01"
Write-Host "Uploading pricing data to: $ingestUrl"

try {
    $response = Invoke-WebRequest -Method POST -Uri $ingestUrl -Headers $headers -Body $payload
    Write-Host "Successfully uploaded pricing data to Log Analytics."
    Write-Host "Status Code: $($response.StatusCode)"
    Write-Host "Response: $($response.Content)"
}
catch {
    Write-Error "Failed to upload pricing data: $($_.Exception.Message)"
    if ($_.Exception.Response) {
        $reader = New-Object System.IO.StreamReader($_.Exception.Response.GetResponseStream())
        $responseBody = $reader.ReadToEnd()
        Write-Error "Response body: $responseBody"
    }
    return
}

Write-Host "Pricing data ingestion completed successfully."