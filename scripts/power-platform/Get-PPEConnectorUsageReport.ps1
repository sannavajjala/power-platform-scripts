<#PSScriptInfo
.VERSION 0.1.0
.GUID 1beaaeb5-c12a-4f47-ab68-310fc6ef6e09
.AUTHOR Power Platform Engineer
.COMPANYNAME Power Platform Engineer
.COPYRIGHT (c) Power Platform Engineer. MIT License.
.TAGS PowerPlatform PowerApps PowerAutomate Connectors Connections DLP DataPolicy Governance Admin Report Architecture
.LICENSEURI https://github.com/sannavajjala/power-platform-scripts/blob/main/LICENSE
.PROJECTURI https://powerplatformengineer.com/tools/connector-usage-report-script/
.EXTERNALMODULEDEPENDENCIES Microsoft.PowerApps.Administration.PowerShell
.RELEASENOTES Initial release.
#>

<#
.SYNOPSIS
    Shows which connectors are actually in use, per environment and across the tenant.

.DESCRIPTION
    Read only. Counts connections per connector in every environment you administer, with the number of
    distinct people who created them and how many connections are in an error state. Use it before you
    design or tighten data loss prevention policies, so you know what a policy change would break.

    Writes connector-usage-by-environment.csv and connector-usage-tenant.csv to OutputPath, and returns
    the tenant-wide summary.

    Requirements: Windows PowerShell 5.1 and Microsoft.PowerApps.Administration.PowerShell with a
    Power Platform administrator role (environment admins see only their environments).

.PARAMETER EnvironmentName
    Optional environment IDs or display names to scan. Default: all.

.PARAMETER OutputPath
    Folder for the CSV files. Created if missing. Default: current folder.

.PARAMETER SkipConnect
    Use an existing Add-PowerAppsAccount session.

.EXAMPLE
    .\Get-PPEConnectorUsageReport.ps1

.LINK
    https://powerplatformengineer.com/tools/connector-usage-report-script/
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

if (-not (Get-Command -Name Get-AdminPowerAppConnection -ErrorAction SilentlyContinue)) {
    throw 'Microsoft.PowerApps.Administration.PowerShell is required. Install it in Windows PowerShell 5.1 with: Install-Module Microsoft.PowerApps.Administration.PowerShell -Scope CurrentUser'
}
if (-not $SkipConnect) { Add-PowerAppsAccount | Out-Null }
if (-not (Test-Path -Path $OutputPath)) { New-Item -Path $OutputPath -ItemType Directory -Force | Out-Null }

$environments = @(Get-AdminPowerAppEnvironment)
if ($EnvironmentName) {
    $environments = @($environments | Where-Object {
            $EnvironmentName -contains (Get-PPEValue $_ 'EnvironmentName') -or $EnvironmentName -contains (Get-PPEValue $_ 'DisplayName')
        })
}

$connections = New-Object System.Collections.Generic.List[object]
foreach ($env in $environments) {
    $envId = Get-PPEValue $env 'EnvironmentName'
    $envName = Get-PPEValue $env 'DisplayName'
    try {
        foreach ($c in @(Get-AdminPowerAppConnection -EnvironmentName $envId -ErrorAction Stop)) {
            $statusText = (@(Get-PPEValue $c 'Statuses') | ForEach-Object { Get-PPEValue $_ 'status' } | Where-Object { $_ }) -join ';'
            $creator = Get-PPEValue $c 'CreatedBy.id'
            if (-not $creator) { $creator = Get-PPEValue $c 'CreatedBy.email' }
            $connections.Add([pscustomobject]@{
                    Environment = $envName
                    Connector   = [string](Get-PPEValue $c 'ConnectorName')
                    Creator     = [string]$creator
                    IsError     = ($statusText -match 'Error')
                })
        }
    }
    catch {
        Write-Warning ('Could not read connections in {0}: {1}' -f $envName, $_.Exception.Message)
    }
}

$byEnvironment = foreach ($g in ($connections | Group-Object -Property Environment, Connector)) {
    $first = $g.Group | Select-Object -First 1
    [pscustomobject][ordered]@{
        Environment      = $first.Environment
        Connector        = $first.Connector
        Connections      = $g.Count
        DistinctCreators = @($g.Group | ForEach-Object { $_.Creator } | Where-Object { $_ } | Sort-Object -Unique).Count
        InError          = @($g.Group | Where-Object { $_.IsError }).Count
    }
}
$byEnvironment = @($byEnvironment | Sort-Object -Property Environment, @{ Expression = 'Connections'; Descending = $true })

$tenant = foreach ($g in ($connections | Group-Object -Property Connector)) {
    [pscustomobject][ordered]@{
        Connector        = $g.Name
        Environments     = @($g.Group | ForEach-Object { $_.Environment } | Sort-Object -Unique).Count
        Connections      = $g.Count
        DistinctCreators = @($g.Group | ForEach-Object { $_.Creator } | Where-Object { $_ } | Sort-Object -Unique).Count
        InError          = @($g.Group | Where-Object { $_.IsError }).Count
    }
}
$tenant = @($tenant | Sort-Object -Property Connections -Descending)

$byEnvironment | Export-Csv -Path (Join-Path $OutputPath 'connector-usage-by-environment.csv') -NoTypeInformation -Encoding UTF8
$tenant | Export-Csv -Path (Join-Path $OutputPath 'connector-usage-tenant.csv') -NoTypeInformation -Encoding UTF8
Write-Information -MessageData ('{0} connections across {1} connectors in {2} environments.' -f $connections.Count, $tenant.Count, $environments.Count) -InformationAction Continue
$tenant
