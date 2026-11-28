#requires -Version 5.1
<#
.SYNOPSIS
  Deploys to the HoloLens 2 via Windows Device Portal (official deployment API).

.DESCRIPTION
  - If build\hololens2 contains an ARM64 .msix/.appx(bundle) (variant B):
    upload incl. dependencies, poll install state, launch, check crash dumps.
  - Otherwise (variant A, current decision): verify Microsoft Edge on the device
    and launch it. Installing web.whatsapp.com as web app and linking the account
    are manual steps on the device (docs/INSTALLATION.md) - they need the user.
#>
[CmdletBinding()]
param([string]$Address, [pscredential]$Credential, [switch]$NonInteractive)

$ErrorActionPreference = 'Stop'
$modDir = Join-Path $PSScriptRoot '..\src\shared\powershell'
Import-Module (Join-Path $modDir 'WhatsAppXR.Common.psm1') -Force
Import-Module (Join-Path $modDir 'WhatsAppXR.Wdp.psm1') -Force
. (Join-Path $PSScriptRoot '_HoloLensSession.ps1')
$null = Initialize-XrLog -Name 'deploy_hololens'

$s = Open-XrHoloLensSession -Address $Address -Credential $Credential -NonInteractive:$NonInteractive
if (-not $s) {
    Add-XrResult -Area 'Deploy HoloLens' -Check 'Device Portal' -Status 'BLOCKED' -Detail 'HoloLens not reachable - run scripts\DIAGNOSTICS.ps1 for details.'
    $null = Export-XrReport -Name 'deploy_hololens'
    exit 2
}
Add-XrResult -Area 'Deploy HoloLens' -Check 'Device Portal' -Status 'PASS' -Detail "$($s.BaseUri) $($s.OsInfo.OsVersion)"

try {
    $buildDir = Join-Path (Get-XrRoot) 'build\hololens2'
    $pkg = $null
    if (Test-Path $buildDir) {
        $pkg = Get-ChildItem $buildDir -Recurse -Include '*.msixbundle', '*.appxbundle', '*.msix', '*.appx' |
            Where-Object { $_.FullName -notmatch '\\Dependencies\\' } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    }

    if ($pkg) {
        $deps = @(Get-ChildItem (Split-Path $pkg.FullName) -Recurse -Include '*.appx', '*.msix' -ErrorAction SilentlyContinue |
                Where-Object { $_.FullName -match '\\Dependencies\\(ARM64|arm64)\\' } | ForEach-Object FullName)
        Write-XrLog -Message ("Installing {0} with {1} dependencies" -f $pkg.Name, $deps.Count)
        $res = Install-XrWdpPackage -Session $s -PackagePath $pkg.FullName -DependencyPaths $deps
        if (-not $res.Success) {
            Add-XrResult -Area 'Deploy HoloLens' -Check 'Installation' -Status 'FAIL' -Detail $res.Body
            $null = Export-XrReport -Name 'deploy_hololens'; exit 1
        }
        Add-XrResult -Area 'Deploy HoloLens' -Check 'Installation' -Status 'PASS' -Detail $pkg.Name
        $own = Find-XrWdpPackage -Session $s -Like 'Hubfour.WhatsAppXR*' | Select-Object -First 1
        if ($own) {
            $r = Start-XrWdpApp -Session $s -Package $own
            if ($r.StatusCode -eq 200) { Add-XrResult -Area 'Deploy HoloLens' -Check 'Anwendungsstart' -Status 'PASS' -Detail $own.PackageFullName }
            else { Add-XrResult -Area 'Deploy HoloLens' -Check 'Anwendungsstart' -Status 'FAIL' -Detail "HTTP $($r.StatusCode) $($r.Error)" }
            Start-Sleep -Seconds 10
            $dumps = @(Get-XrWdpCrashDumps -Session $s | Where-Object { "$($_.PackageFullName)" -like 'Hubfour.WhatsAppXR*' })
            if ($dumps.Count -gt 0) { Add-XrResult -Area 'Deploy HoloLens' -Check 'Crash-Dumps' -Status 'FAIL' -Detail ("{0} dump(s)" -f $dumps.Count) }
            else { Add-XrResult -Area 'Deploy HoloLens' -Check 'Crash-Dumps (10 s nach Start)' -Status 'PASS' -Detail 'none' }
        }
    }
    else {
        Write-XrLog -Message 'No own package in build\hololens2 - variant A: Microsoft Edge + WhatsApp Web.'
        $edge = Find-XrWdpPackage -Session $s -Like 'Microsoft.MicrosoftEdge.Stable*' | Select-Object -First 1
        if (-not $edge) { $edge = Find-XrWdpPackage -Session $s -Like 'Microsoft.MicrosoftEdge*' | Select-Object -First 1 }
        if (-not $edge) {
            Add-XrResult -Area 'Deploy HoloLens' -Check 'Microsoft Edge' -Status 'FAIL' -Detail 'Edge package not found on device'
        }
        else {
            Add-XrResult -Area 'Deploy HoloLens' -Check 'Microsoft Edge' -Status 'PASS' -Detail ("{0} {1}" -f $edge.Name, (Format-XrPackageVersion $edge.Version))
            $r = Start-XrWdpApp -Session $s -Package $edge
            if ($r.StatusCode -eq 200) { Add-XrResult -Area 'Deploy HoloLens' -Check 'Edge gestartet' -Status 'PASS' -Detail 'via /api/taskmanager/app' }
            else { Add-XrResult -Area 'Deploy HoloLens' -Check 'Edge gestartet' -Status 'FAIL' -Detail "HTTP $($r.StatusCode) $($r.Error) $($r.Body)" }
        }
        Write-Host ''
        Write-Host 'Next steps on the HoloLens (manual, see docs\INSTALLATION.md):' -ForegroundColor Cyan
        Write-Host '  1. In Edge open https://web.whatsapp.com/'
        Write-Host '  2. Choose "Link with phone number" (a phone camera cannot see a hologram QR code)'
        Write-Host '  3. Enter the 8-character code on the phone: WhatsApp > Linked devices'
        Write-Host '  4. Edge menu (...) > Apps > Install this site as an app  -> tile in Start menu'
    }
}
finally {
    $s.Client.Dispose()
    $null = Export-XrReport -Name 'deploy_hololens'
}
