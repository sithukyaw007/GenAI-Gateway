param(
    [string]$PriceFile = '../lookups/costQuota.json',
    [string]$DCREndpoint = 'https://{DCR_Name}.logs.z1.ingest.monitor.azure.com',
    [string]$DCRImmutableId = 'DCR_Immutable_Id_Here',
    [string]$StreamName = 'Custom-Json-SUBSCRIPTION_QUOTA_CL'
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

Write-Host "Using Cost Quota file path: $resolvedPriceFile"
$fileItems = $null
if ($resolvedPriceFile -and (Test-Path -LiteralPath $resolvedPriceFile)) {
    Write-Host "Reading local Cost Quota file: $resolvedPriceFile"
    try {
        $json = Get-Content -Raw -Path $resolvedPriceFile | ConvertFrom-Json
        if ($json) { 
            $fileItems = $json 
            Write-Host "Successfully loaded $($fileItems.Count) Cost Quota items from file."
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
    Write-Error "No Cost Quota data available from file. Aborting."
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
        Subscription      = $item.Subscription
        CostQuota         = $item.CostQuota
        Currency          = $item.Currency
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
Write-Host "Uploading Cost Quota data to: $ingestUrl"

try {
    $response = Invoke-WebRequest -Method POST -Uri $ingestUrl -Headers $headers -Body $payload
    Write-Host "Successfully uploaded Cost Quota data to Log Analytics."
    Write-Host "Status Code: $($response.StatusCode)"
    Write-Host "Response: $($response.Content)"
}
catch {
    Write-Error "Failed to upload Cost Quota data: $($_.Exception.Message)"
    if ($_.Exception.Response) {
        $reader = New-Object System.IO.StreamReader($_.Exception.Response.GetResponseStream())
        $responseBody = $reader.ReadToEnd()
        Write-Error "Response body: $responseBody"
    }
    return
}

Write-Host "Cost Quota data ingestion completed successfully."