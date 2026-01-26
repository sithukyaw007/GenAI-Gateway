<#
.SYNOPSIS
Ensures an AAD application exists with deterministic App Roles for APIM products and its service principal.

.DESCRIPTION
Idempotent: repeated executions yield the same application, roles, and service principal.
Existing roles are preserved (IDs retained) and missing roles are added using deterministic GUIDs.

.PARAMETER AppRegistrationName
Display name of the AAD application.

.PARAMETER Products
Hashtable mapping APIM product names to one or more managed identity service principal object IDs.

.PARAMETER SkipLogin
Skips Connect-AzAccount if already authenticated.

.EXAMPLE
.\ManagedIdentityAppRoleAssignment.ps1 -Verbose
#>
[CmdletBinding()]
param(
    [Parameter()] [string] $AppRegistrationName = "Enterprise Knowledge ACI Client - Development",
    # Products (hashtable: Name -> ObjectId or array of ObjectIds)
    [Parameter()] [hashtable] $Products = @{}, # @{ "Gold" = @("xxxxxxx-xxxxx-xxxx-xxxx-xxxxxxxxx", "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxx"); "Silver" = ""; "Platinum" = "" }
    [switch] $SkipLogin
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

if (-not $SkipLogin) {
    Write-Verbose "Connecting to Azure..."
    Connect-AzAccount -ErrorAction Stop | Out-Null
}

function Get-DeterministicGuid {
    param([Parameter(Mandatory)][string] $Seed)
    $sha1 = [System.Security.Cryptography.SHA1]::Create()
    try {
        $hash = $sha1.ComputeHash([Text.Encoding]::UTF8.GetBytes($Seed))
    }
    finally {
        $sha1.Dispose()
    }
    $bytes = $hash[0..15]
    if ($bytes.Length -ne 16) {
        throw "Expected 16 bytes, got $($bytes.Length)."
    }
    # Set version (5) and variant bits
    $bytes[6] = ($bytes[6] -band 0x0F) -bor 0x50
    $bytes[8] = ($bytes[8] -band 0x3F) -bor 0x80
    # Build GUID string manually to avoid constructor overload ambiguity
    $guidString = ('{0:x2}{1:x2}{2:x2}{3:x2}-{4:x2}{5:x2}-{6:x2}{7:x2}-{8:x2}{9:x2}-{10:x2}{11:x2}{12:x2}{13:x2}{14:x2}{15:x2}' -f $bytes)
    return [System.Guid]::Parse($guidString)
}

Write-Verbose "Locating existing application '$AppRegistrationName'..."
$existingApp = Get-AzADApplication -DisplayName "$AppRegistrationName" -ErrorAction SilentlyContinue | Select-Object -First 1

# Fail fast if the application does not already exist
if (-not $existingApp) {
    Write-Error "Application '$AppRegistrationName' does not exist. Create it manually before running this script."
    throw "Application '$AppRegistrationName' not found. Aborting."
}

# NEW: safe collection of existing roles (handles null $existingApp or null AppRole)
$existingAppRoles = if ($existingApp -and $existingApp.AppRole) { $existingApp.AppRole } else { @() }

# Build desired roles from Products keys
$productNames = $Products.Keys
$desiredRoles = foreach ($name in $productNames) {
    $safeName = ($name -replace '\s+', '')
    if ($safeName.Length -gt 0) { $safeName = $safeName.Substring(0, 1).ToUpper() + $safeName.Substring(1) }
    $value = "Product.$safeName.all"
    $match = $existingAppRoles | Where-Object { $_.Value -eq $value }
    if ($match) {
        Write-Verbose "Preserving existing role for '$name'."
        @{
            Id                = $match.Id
            IsEnabled         = $match.IsEnabled
            DisplayName       = $match.DisplayName
            Description       = $match.Description
            Value             = $match.Value
            AllowedMemberType = $match.AllowedMemberType
        }
    }
    else {
        Write-Verbose "Adding new role for '$name'."
        @{
            Id                = Get-DeterministicGuid -Seed $value
            IsEnabled         = $true
            DisplayName       = "APIM Product $name Access Role"
            Description       = "Role assigned to APIM Managed Identity for accessing $name backend services."
            Value             = $value
            AllowedMemberType = @("Application")
        }
    }
}

try {
    # Keep original product roles collection for later assignment operations
    $productRoles = $desiredRoles

    # Include any non-product roles (do not remove these)
    $nonProductExistingRoles = $existingAppRoles | Where-Object { $_.Value -notmatch '^Product\.' }
    $nonProductRoleHashtables = @(foreach ($r in $nonProductExistingRoles) {
            @{ Id = $r.Id; IsEnabled = $r.IsEnabled; DisplayName = $r.DisplayName; Description = $r.Description; Value = $r.Value; AllowedMemberType = $r.AllowedMemberType }
        })

    # Product roles that exist but are NOT desired anymore (user removed them from -Products)
    $removedProductRoles = $existingAppRoles | Where-Object { $_.Value -match '^Product\.' -and ($productRoles.Value -notcontains $_.Value) }

    # Final desired full role set (desired product roles + preserved non-product roles)
    $finalDesiredRoles = @($productRoles) + @($nonProductRoleHashtables)

    # Determine if any change (including removals)
    $existingValuesSorted = $existingAppRoles.Value | Sort-Object
    $finalValuesSorted = $finalDesiredRoles.Value | Sort-Object
    $existingCount = @($existingAppRoles).Count
    $finalCount = @($finalDesiredRoles).Count
    $removedCount = @($removedProductRoles).Count
    $rolesChanged = (
        ($existingValuesSorted -ne $finalValuesSorted) -or
        ($existingCount -ne $finalCount) -or
        ($removedCount -gt 0)
    )

    if ($rolesChanged) {
        if ($removedProductRoles.Count -gt 0) {
            Write-Verbose "Disabling removed product roles prior to deletion (AAD requirement)."
            # First pass: disable roles to be removed while keeping all existing roles
            $disablePassRoles = foreach ($r in $existingAppRoles) {
                $isRemoved = $removedProductRoles.Id -contains $r.Id
                @{ Id = $r.Id; IsEnabled = $(if ($isRemoved) { $false } else { $r.IsEnabled }); DisplayName = $r.DisplayName; Description = $r.Description; Value = $r.Value; AllowedMemberType = $r.AllowedMemberType }
            }
            Update-AzADApplication -ObjectId $existingApp.Id -AppRole $disablePassRoles | Out-Null
            $existingApp = Get-AzADApplication -ObjectId $existingApp.Id
            Write-Verbose "Disabled roles marked for removal. Proceeding with final role set update."
        }

        Write-Verbose "Updating roles on existing application with final desired set."
        Update-AzADApplication -ObjectId $existingApp.Id -AppRole $finalDesiredRoles | Out-Null
        $existingApp = Get-AzADApplication -ObjectId $existingApp.Id
    }
    else {
        Write-Verbose "Roles already up to date."
    }

    # Ensure service principal exists
    Write-Verbose "Ensuring service principal exists."
    $sp = Get-AzADServicePrincipal -AppId $existingApp.AppId -ErrorAction SilentlyContinue
    if (-not $sp) {
        Write-Verbose "Creating service principal."
        $sp = New-AzADServicePrincipal -AppId $existingApp.AppId
    }
    else {
        Write-Verbose "Service principal already exists."
    }

    # NEW: Assign roles to managed identity service principals
    $roleAssignmentSummary = @()
    foreach ($productName in $productNames) {
        $identityIds = $Products[$productName]
        if (-not $identityIds) { continue }
        if (-not ($identityIds -is [System.Collections.IEnumerable])) { $identityIds = @($identityIds) }
        $safeName = ($productName -replace '\s+', '')
        if ($safeName.Length -gt 0) { $safeName = $safeName.Substring(0, 1).ToUpper() + $safeName.Substring(1) }
        $value = "Product.$safeName.all"
        $role = $productRoles | Where-Object { $_.Value -eq $value }
        if (-not $role) {
            Write-Warning "Role for product '$productName' not found; skipping assignments."
            continue
        }
        foreach ($miId in $identityIds) {
            if (-not $miId) { continue }
            # RE-ENABLED: verify managed identity service principal exists
            $miSp = Get-AzADServicePrincipal -ObjectId $miId -ErrorAction SilentlyContinue
            if (-not $miSp) {
                Write-Warning "Managed Identity service principal '$miId' not found; skipping for product '$productName'."
                continue
            }
            $existingAssignments = Get-AzADServicePrincipalAppRoleAssignment -ServicePrincipalId $miId -ErrorAction SilentlyContinue
            if (-not $existingAssignments) { $existingAssignments = @() }
            # Ensure $existingAssignments is always an array
            # UPDATED: compare ResourceId to $sp.Id (service principal of the app)
            $already = $existingAssignments | Where-Object { 
                $_.ResourceId -eq $sp.Id -and $_.AppRoleId -eq $role.Id
            }
            if (-not $already) {
                Write-Verbose "Assigning role '$value' to managed identity '$miId'."
                # FIX: ResourceId changed from $existingApp.Id (application object id) to $sp.Id (service principal object id)
                try {
                    New-AzADServicePrincipalAppRoleAssignment -ServicePrincipalId $miId -ResourceId $sp.Id -AppRoleId $role.Id | Out-Null
                    $roleAssignmentSummary += [pscustomobject]@{
                        ProductName       = $productName
                        ManagedIdentityId = $miId
                        RoleValue         = $value
                        AssignmentStatus  = "Created"
                    }
                }
                catch {
                    Write-Warning "Failed to assign role '$value' to managed identity '$miId': $_"
                    $roleAssignmentSummary += [pscustomobject]@{
                        ProductName       = $productName
                        ManagedIdentityId = $miId
                        RoleValue         = $value
                        AssignmentStatus  = "Failed"
                        Error             = $_.Exception.Message
                    }
                }
            }
            else {
                Write-Verbose "Managed identity '$miId' already has role '$value'."
                $roleAssignmentSummary += [pscustomobject]@{
                    ProductName       = $productName
                    ManagedIdentityId = $miId
                    RoleValue         = $value
                    AssignmentStatus  = "Existing"
                }
            }
        }
    }
}
catch {
    Write-Error "Failed: $_"
    throw
}

# Ensure AppId URI exposed as api://<AppId>
$expectedAppIdUri = "api://$($existingApp.AppId)"
if (-not $existingApp.IdentifierUri -or ($existingApp.IdentifierUri -notcontains $expectedAppIdUri) -or $existingApp.IdentifierUri.Count -ne 1) {
    Write-Verbose "Setting AppId URI to '$expectedAppIdUri'."
    Update-AzADApplication -ObjectId $existingApp.Id -IdentifierUri $expectedAppIdUri | Out-Null
    $existingApp = Get-AzADApplication -ObjectId $existingApp.Id
}
else {
    Write-Verbose "AppId URI already set."
}

Write-Verbose "Completed successfully."
# Optional output object
[pscustomobject]@{
    ApplicationDisplayName = $existingApp.DisplayName
    ApplicationId          = $existingApp.AppId
    ObjectId               = $existingApp.Id
    AppIdUri               = $expectedAppIdUri
    RoleValues             = $productRoles.Value
    ServicePrincipalId     = $sp.Id
    RoleAssignmentSummary  = $roleAssignmentSummary
}

Write-Output "`n******* Values to be used in the Terraform tfvars ******** `n"
Write-Output "To be used in the Terraform tfvars: apim_api_config > entraIDAuthentication"
[pscustomobject]@{
    app_client_id = $existingApp.AppId
}