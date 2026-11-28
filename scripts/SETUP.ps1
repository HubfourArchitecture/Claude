#requires -Version 5.1
<#
.SYNOPSIS
  Checks development prerequisites and - only with -Install and per-item
  confirmation - installs missing tools via winget (official sources only).

.DESCRIPTION
  Without -Install this script is read-only.
  Never changes firewall, execution policy, developer mode or other system settings.
  Visual Studio is NOT installed automatically (several GB, only needed for variant B);
  the required workloads are printed instead.
#>
[CmdletBinding()]
param([switch]$Install, [switch]$Yes)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..\src\shared\powershell\WhatsAppXR.Common.psm1') -Force
Import-Module (Join-Path $PSScriptRoot '..\src\shared\powershell\WhatsAppXR.Adb.psm1') -Force
$null = Initialize-XrLog -Name 'setup'

if (-not (Test-XrWindows)) { Write-XrLog -Level ERROR -Message 'SETUP.ps1 must run on Windows.'; exit 1 }

$tools = @(
    @{ Name = 'Git';                     Test = { Test-XrCommand git };              WingetId = 'Git.Git';              Needed = 'Versionsverwaltung' },
    @{ Name = 'Android platform-tools';  Test = { [bool](Get-XrAdbPath) };          WingetId = 'Google.PlatformTools'; Needed = 'adb fuer Meta Quest 3' },
    @{ Name = 'PowerShell 7';            Test = { Test-XrCommand pwsh };             WingetId = 'Microsoft.PowerShell'; Needed = 'optional, Skripte laufen auch mit Windows PowerShell 5.1' }
)

$hasWinget = Test-XrCommand winget
foreach ($t in $tools) {
    if (& $t.Test) { Add-XrResult -Area 'Setup' -Check $t.Name -Status 'PASS' -Detail 'present'; continue }
    Add-XrResult -Area 'Setup' -Check $t.Name -Status 'WARN' -Detail "missing ($($t.Needed))"
    if (-not $Install) { continue }
    if (-not $hasWinget) { Write-XrLog -Level WARN -Message "winget not available - install $($t.Name) manually."; continue }
    if (Confirm-XrAction -Question "Install $($t.Name) via 'winget install --id $($t.WingetId) -e --source winget'?" -Yes:$Yes) {
        & winget install --id $t.WingetId -e --source winget --accept-package-agreements
        if ($LASTEXITCODE -eq 0) { Add-XrResult -Area 'Setup' -Check "$($t.Name) installiert" -Status 'PASS' -Detail $t.WingetId }
        else { Add-XrResult -Area 'Setup' -Check "$($t.Name) installiert" -Status 'FAIL' -Detail "winget exit $LASTEXITCODE" }
    }
}

$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
if (Test-Path $vswhere) {
    $uwp = @(& $vswhere -all -prerelease -requires Microsoft.VisualStudio.Workload.Universal -property installationPath)
    if ($uwp.Count -gt 0) { Add-XrResult -Area 'Setup' -Check 'Visual Studio UWP-Workload' -Status 'PASS' -Detail $uwp[0] }
    else { Add-XrResult -Area 'Setup' -Check 'Visual Studio UWP-Workload' -Status 'INFO' -Detail 'missing - only needed if variant B (own UWP app) is decided' }
}
else {
    Add-XrResult -Area 'Setup' -Check 'Visual Studio' -Status 'INFO' -Detail 'not installed - only needed for variant B. Workloads: Microsoft.VisualStudio.Workload.Universal (+ ARM64 tools, Windows 11 SDK).'
}

Write-Host ''
Write-Host 'Manual prerequisites (require physical confirmation, cannot be automated):' -ForegroundColor Cyan
Write-Host '  HoloLens 2 : Settings > Update & Security > For developers: Developer Mode, Device Portal, Device discovery = ON; Pair (PIN).'
Write-Host '  Quest 3    : Meta Horizon app on phone > Devices > Developer Mode = ON; in headset accept "Allow USB debugging".'
$null = Export-XrReport -Name 'setup'
