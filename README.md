# Power Platform Engineer Scripts

Free, read-only PowerShell scripts that answer common Power Platform admin and maker questions. Each script is one file: download it, read it, run it, and open the CSV in Excel or Power BI.

Every script has its own page on [powerplatformengineer.com](https://powerplatformengineer.com/script-library/) with requirements, permissions, example output and a changelog.

## Scripts

| Script | For | The question it answers | Page |
|---|---|---|---|
| [Get-PPEMyPowerPlatformResources.ps1](scripts/power-platform/Get-PPEMyPowerPlatformResources.ps1) | Makers and any Power Apps user | Which apps and flows do I have, and in which environments? No admin role needed. | [Details](https://powerplatformengineer.com/tools/my-power-platform-resources-script/) |
| [Find-PPEOrphanedFlows.ps1](scripts/power-platform/Find-PPEOrphanedFlows.ps1) | Power Platform admins | Which cloud flows were created by people who were deleted or disabled in Microsoft Entra ID? | [Details](https://powerplatformengineer.com/tools/find-orphaned-flows-script/) |
| [Get-PPEConnectorUsageReport.ps1](scripts/power-platform/Get-PPEConnectorUsageReport.ps1) | Admins and architects | Which connectors are actually in use, before a data policy changes? | [Details](https://powerplatformengineer.com/tools/connector-usage-report-script/) |

All three are read only: they list and report, and never change, create or delete anything in your tenant.

## Requirements

- Windows PowerShell 5.1 (the Power Apps modules do not support PowerShell 7).
- `Get-PPEMyPowerPlatformResources`: `Microsoft.PowerApps.PowerShell`. Signs in as you and sees only resources you own or that are shared with you.
- `Find-PPEOrphanedFlows`: `Microsoft.PowerApps.Administration.PowerShell` with a Power Platform administrator role, and `Microsoft.Graph.Authentication` with the `User.Read.All` permission.
- `Get-PPEConnectorUsageReport`: `Microsoft.PowerApps.Administration.PowerShell` with a Power Platform administrator role. Environment admins see only their own environments.

Install the modules you need, for example:

```powershell
Install-Module Microsoft.PowerApps.Administration.PowerShell -Scope CurrentUser
Install-Module Microsoft.PowerApps.PowerShell -Scope CurrentUser -AllowClobber
Install-Module Microsoft.Graph.Authentication -Scope CurrentUser
```

## Download and run

1. Download a single script from the `scripts` folder, or every script at once as a [zip of the repository](https://github.com/sannavajjala/power-platform-scripts/archive/refs/heads/main.zip).
2. Read the whole script before you run it.
3. Files downloaded from the internet are blocked by Windows. After reading the script, unblock it:

   ```powershell
   Unblock-File .\Get-PPEConnectorUsageReport.ps1
   ```

4. Run it from Windows PowerShell 5.1, for example:

   ```powershell
   .\Get-PPEConnectorUsageReport.ps1 -OutputPath C:\Reports
   ```

Each script writes its CSV files to `-OutputPath` (the current folder by default) and supports `-SkipConnect` to reuse an existing sign-in session.

## Before you run any script

- Run it first against a test or developer environment.
- Treat the output as sensitive. Reports can contain user names, email addresses and environment details.
- Check the version in the script header against the changelog on its page.

## Feedback

Report a problem or suggest a script through [GitHub issues](https://github.com/sannavajjala/power-platform-scripts/issues) or the [Connect page](https://powerplatformengineer.com/contact/).

These scripts are independent community resources, not official Microsoft products. They are shared for educational and experimental use. No paid implementation, customization, consulting or technical-support services are offered.

## License

[MIT](LICENSE)
