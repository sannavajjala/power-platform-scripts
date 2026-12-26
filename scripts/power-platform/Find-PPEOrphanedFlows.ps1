<#PSScriptInfo
.VERSION 0.1.0
.GUID 8ed45a2c-5528-4b7c-a90d-c6974e8bfbf6
.AUTHOR Power Platform Engineer
.COMPANYNAME Power Platform Engineer
.COPYRIGHT (c) Power Platform Engineer. MIT License.
.TAGS PowerPlatform PowerAutomate Flow Orphaned Owners Entra MicrosoftGraph Governance Admin Report
.LICENSEURI https://github.com/sannavajjala/power-platform-scripts/blob/main/LICENSE
.PROJECTURI https://powerplatformengineer.com/tools/find-orphaned-flows-script/
.EXTERNALMODULEDEPENDENCIES Microsoft.PowerApps.Administration.PowerShell, Microsoft.Graph.Authentication
.RELEASENOTES Initial release.
#>

<#
.SYNOPSIS
    Finds cloud flows whose creator has been deleted or disabled in Microsoft Entra ID.

.DESCRIPTION
    Read only. Lists cloud flows in every environment you administer, looks up each flow's creator in
    Microsoft Entra ID, and flags flows whose creator no longer exists (CreatorDeleted) or is disabled
    (CreatorDisabled). These flows often stop working, or keep running under a departed person's
    connections, and need a new owner.

    Checks the creator only. A flagged flow may still have co-owners; confirm in Power Automate before
    reassigning or removing it.

    Writes flows-creator-status.csv to OutputPath and returns the flagged flows.

    Requirements: Windows PowerShell 5.1; Microsoft.PowerApps.Administration.PowerShell with a Power Platform
    administrator role; Microsoft.Graph.Authentication with User.Read.All.

.PARAMETER EnvironmentName
    Optional environment IDs or display names to scan. Default: all.

.PARAMETER OutputPath
    Folder for the CSV file. Created if missing. Default: current folder.

.PARAMETER SkipConnect
    Use existing Add-PowerAppsAccount and Connect-MgGraph sessions.

.EXAMPLE
    .\Find-PPEOrphanedFlows.ps1

.LINK
    https://powerplatformengineer.com/tools/find-orphaned-flows-script/
#>
#Requires -Version 5.1
[CmdletBinding()]
param(
    [string[]]$EnvironmentName,
    [string]$OutputPath = (Get-Location).Path,
    [switch]$SkipConnect
)

function Get-PPEValue {
    param($InputObject, [string]$Path)
    $current = $InputObject
    foreach ($segment in $Path.Split('.')) {
        if ($null -eq $current) { return $null }
        $prop = $current.PSObject.Properties[$segment]
        if ($null -eq $prop) { return $null }
        $current = $prop.Value
    }
    return $current
}

if (-not (Get-Command -Name Get-AdminFlow -ErrorAction SilentlyContinue)) {
    throw 'Microsoft.PowerApps.Administration.PowerShell is required. Install it in Windows PowerShell 5.1 with: Install-Module Microsoft.PowerApps.Administration.PowerShell -Scope CurrentUser'
}
if (-not (Get-Command -Name Invoke-MgGraphRequest -ErrorAction SilentlyContinue)) {
    throw 'Microsoft.Graph.Authentication is required. Install it with: Install-Module Microsoft.Graph.Authentication -Scope CurrentUser'
}
if (-not $SkipConnect) {
    Add-PowerAppsAccount | Out-Null
    Connect-MgGraph -Scopes 'User.Read.All' -NoWelcome | Out-Null
}
if (-not (Test-Path -Path $OutputPath)) { New-Item -Path $OutputPath -ItemType Directory -Force | Out-Null }

$environments = @(Get-AdminPowerAppEnvironment)
if ($EnvironmentName) {
    $environments = @($environments | Where-Object {
            $EnvironmentName -contains (Get-PPEValue $_ 'EnvironmentName') -or $EnvironmentName -contains (Get-PPEValue $_ 'DisplayName')
        })
}

$flows = New-Object System.Collections.Generic.List[object]
foreach ($env in $environments) {
    $envId = Get-PPEValue $env 'EnvironmentName'
    $envName = Get-PPEValue $env 'DisplayName'
    try {
        foreach ($f in @(Get-AdminFlow -EnvironmentName $envId -ErrorAction Stop)) {
            $flows.Add([pscustomobject]@{
                    Flow        = Get-PPEValue $f 'DisplayName'
                    Environment = $envName
                    Enabled     = Get-PPEValue $f 'Enabled'
                    CreatorId   = [string](Get-PPEValue $f 'CreatedBy.userId')
                    Modified    = Get-PPEValue $f 'LastModifiedTime'
                    FlowId      = Get-PPEValue $f 'FlowName'
                })
        }
    }
    catch {
        Write-Warning ('Could not read flows in {0}: {1}' -f $envName, $_.Exception.Message)
    }
}

# Look up each distinct creator once.
$creatorStatus = @{}
$creatorUpn = @{}
foreach ($id in @($flows | ForEach-Object { $_.CreatorId } | Where-Object { $_ } | Sort-Object -Unique)) {
    try {
        $u = Invoke-MgGraphRequest -Method GET -Uri ("https://graph.microsoft.com/v1.0/users/{0}?`$select=id,userPrincipalName,accountEnabled" -f $id) -OutputType PSObject
        $creatorUpn[$id] = $u.userPrincipalName
        if ($u.accountEnabled -eq $false) { $creatorStatus[$id] = 'Disabled' } else { $creatorStatus[$id] = 'Active' }
    }
    catch {
        $msg = $_.Exception.Message
        if ($msg -match '404|NotFound|Request_ResourceNotFound|does not exist') { $creatorStatus[$id] = 'Deleted' }
        else { $creatorStatus[$id] = 'LookupFailed' }
    }
}

$rows = foreach ($f in $flows) {
    $status = 'Unknown'
    if ($f.CreatorId -and $creatorStatus.ContainsKey($f.CreatorId)) { $status = $creatorStatus[$f.CreatorId] }
    $flag = ''
    if ($status -eq 'Deleted') { $flag = 'CreatorDeleted' } elseif ($status -eq 'Disabled') { $flag = 'CreatorDisabled' }
    $upn = $null
    if ($f.CreatorId) { $upn = $creatorUpn[$f.CreatorId] }
    [pscustomobject][ordered]@{
        Flow          = $f.Flow
        Environment   = $f.Environment
        Enabled       = $f.Enabled
        CreatorStatus = $status
        CreatorUpn    = $upn
        CreatorId     = $f.CreatorId
        LastModified  = $f.Modified
        ReviewFlag    = $flag
        FlowId        = $f.FlowId
    }
}
$rows = @($rows)
$rows | Sort-Object -Property ReviewFlag, Environment, Flow -Descending |
    Export-Csv -Path (Join-Path $OutputPath 'flows-creator-status.csv') -NoTypeInformation -Encoding UTF8

$flagged = @($rows | Where-Object { $_.ReviewFlag })
Write-Information -MessageData ('{0} flows checked; {1} have a deleted or disabled creator.' -f $rows.Count, $flagged.Count) -InformationAction Continue
$flagged
