<#PSScriptInfo
.VERSION 0.1.0
.GUID 7ed7c0d7-4771-420b-9c52-b59de9462b70
.AUTHOR Power Platform Engineer
.COMPANYNAME Power Platform Engineer
.COPYRIGHT (c) Power Platform Engineer. MIT License.
.TAGS PowerPlatform PowerApps PowerAutomate Flow Maker Inventory Handover Report
.LICENSEURI https://github.com/sannavajjala/power-platform-scripts/blob/main/LICENSE
.PROJECTURI https://powerplatformengineer.com/tools/my-power-platform-resources-script/
.EXTERNALMODULEDEPENDENCIES Microsoft.PowerApps.PowerShell
.RELEASENOTES Initial release.
#>

<#
.SYNOPSIS
    Lists the canvas apps and cloud flows you can access in every Power Platform environment. No admin role needed.

.DESCRIPTION
    Read only. Signs in as you and lists, per environment, the canvas apps and cloud flows you own or that
    are shared with you, with owner and last modified date. Useful before a role change or leaving a team,
    for a handover, or simply to find that app you built two years ago.

    Uses the maker module Microsoft.PowerApps.PowerShell, which shows only resources you own or that are
    shared with you. Runs in Windows PowerShell 5.1.

    Writes my-power-platform-resources.csv to OutputPath and returns the rows.

.PARAMETER OutputPath
    Folder for the CSV file. Created if missing. Default: current folder.

.PARAMETER SkipConnect
    Use an existing Add-PowerAppsAccount session.

.EXAMPLE
    .\Get-PPEMyPowerPlatformResources.ps1

.LINK
    https://powerplatformengineer.com/tools/my-power-platform-resources-script/
#>
#Requires -Version 5.1
[CmdletBinding()]
param(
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

if (-not (Get-Command -Name Get-PowerAppEnvironment -ErrorAction SilentlyContinue)) {
    throw 'Microsoft.PowerApps.PowerShell is required. Install it in Windows PowerShell 5.1 with: Install-Module Microsoft.PowerApps.PowerShell -Scope CurrentUser -AllowClobber'
}
if (-not $SkipConnect) { Add-PowerAppsAccount | Out-Null }
if (-not (Test-Path -Path $OutputPath)) { New-Item -Path $OutputPath -ItemType Directory -Force | Out-Null }

$environments = @(Get-PowerAppEnvironment)
$rows = New-Object System.Collections.Generic.List[object]

foreach ($env in $environments) {
    $envId = Get-PPEValue $env 'EnvironmentName'
    $envName = Get-PPEValue $env 'DisplayName'

    try {
        foreach ($app in @(Get-PowerApp -EnvironmentName $envId -ErrorAction Stop)) {
            $owner = Get-PPEValue $app 'Owner.displayName'
            $rows.Add([pscustomobject][ordered]@{
                    Type         = 'Canvas app'
                    Name         = Get-PPEValue $app 'DisplayName'
                    Environment  = $envName
                    Owner        = $owner
                    State        = ''
                    LastModified = Get-PPEValue $app 'LastModifiedTime'
                    Id           = Get-PPEValue $app 'AppName'
                })
        }
    }
    catch {
        Write-Warning ('Could not read apps in {0}: {1}' -f $envName, $_.Exception.Message)
    }

    try {
        foreach ($flow in @(Get-Flow -EnvironmentName $envId -ErrorAction Stop)) {
            $state = 'Off'
            if ([bool](Get-PPEValue $flow 'Enabled')) { $state = 'On' }
            $rows.Add([pscustomobject][ordered]@{
                    Type         = 'Cloud flow'
                    Name         = Get-PPEValue $flow 'DisplayName'
                    Environment  = $envName
                    Owner        = ''
                    State        = $state
                    LastModified = Get-PPEValue $flow 'LastModifiedTime'
                    Id           = Get-PPEValue $flow 'FlowName'
                })
        }
    }
    catch {
        Write-Warning ('Could not read flows in {0}: {1}' -f $envName, $_.Exception.Message)
    }
}

$sorted = @($rows | Sort-Object -Property Environment, Type, Name)
$sorted | Export-Csv -Path (Join-Path $OutputPath 'my-power-platform-resources.csv') -NoTypeInformation -Encoding UTF8
Write-Information -MessageData ('{0} apps and flows found across {1} environments.' -f $sorted.Count, $environments.Count) -InformationAction Continue
$sorted
