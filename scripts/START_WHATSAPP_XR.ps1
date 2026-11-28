#requires -Version 5.1
<#
.SYNOPSIS
  Central starter: detects connected devices and starts the components each one needs.

.DESCRIPTION
  Current architecture (variant A on both platforms, docs/ARCHITECTURE.md):
  - HoloLens 2 : launches Microsoft Edge via Device Portal. WhatsApp runs as
                 web.whatsapp.com web app inside Edge (tile in the Start menu).
  - Quest 3    : launches the official WhatsApp app via adb.
  No PC-side host process is needed for variant A.
#>
[CmdletBinding()]
param([switch]$NonInteractive)

$ErrorActionPreference = 'Stop'
$modDir = Join-Path $PSScriptRoot '..\src\shared\powershell'
Import-Module (Join-Path $modDir 'WhatsAppXR.Common.psm1') -Force
Import-Module (Join-Path $modDir 'WhatsAppXR.Wdp.psm1') -Force
Import-Module (Join-Path $modDir 'WhatsAppXR.Adb.psm1') -Force
. (Join-Path $PSScriptRoot '_HoloLensSession.ps1')
$null = Initialize-XrLog -Name 'start'
$cfg = Get-XrConfig
$any = $false

Write-Host ''
Write-Host 'WhatsApp XR - Geraeteerkennung' -ForegroundColor Cyan
Write-Host '--------------------------------' -ForegroundColor DarkGray

# ---- HoloLens 2
if ([bool]$cfg.hololens2.enabled) {
    $s = $null
    try { $s = Open-XrHoloLensSession -NonInteractive:$NonInteractive } catch { Add-XrResult -Area 'Start' -Check 'HoloLens 2' -Status 'FAIL' -Detail $_.Exception.Message }
    if ($s) {
        $any = $true
        try {
            $own = Find-XrWdpPackage -Session $s -Like 'Hubfour.WhatsAppXR*' | Select-Object -First 1
            $target = $own
            if (-not $target) { $target = Find-XrWdpPackage -Session $s -Like 'Microsoft.MicrosoftEdge.Stable*' | Select-Object -First 1 }
            if (-not $target) { $target = Find-XrWdpPackage -Session $s -Like 'Microsoft.MicrosoftEdge*' | Select-Object -First 1 }
            if ($target) {
                $r = Start-XrWdpApp -Session $s -Package $target
                if ($r.StatusCode -eq 200) { Add-XrResult -Area 'Start' -Check 'HoloLens 2' -Status 'PASS' -Detail "$($target.Name) started - open the WhatsApp web-app tile / web.whatsapp.com" }
                else { Add-XrResult -Area 'Start' -Check 'HoloLens 2' -Status 'FAIL' -Detail "launch HTTP $($r.StatusCode) $($r.Error)" }
            }
            else { Add-XrResult -Area 'Start' -Check 'HoloLens 2' -Status 'FAIL' -Detail 'neither own app nor Edge found' }
        }
        finally { $s.Client.Dispose() }
    }
    else { Add-XrResult -Area 'Start' -Check 'HoloLens 2' -Status 'INFO' -Detail 'not connected' }
}

# ---- Quest 3
if ([bool]$cfg.metaquest3.enabled) {
    if (-not (Get-XrAdbPath)) { Add-XrResult -Area 'Start' -Check 'Quest 3' -Status 'INFO' -Detail 'adb not installed (scripts\SETUP.ps1 -Install)' }
    else {
        $q = Find-XrQuestDevice -Serial $cfg.metaquest3.adbSerial
        if ($q -and $q.State -eq 'device') {
            $any = $true
            $pkg = @(Find-XrAndroidPackages -Serial $q.Serial -Pattern '(?i)whatsapp') | Select-Object -First 1
            if ($pkg) {
                $r = Start-XrAndroidApp -Serial $q.Serial -Package $pkg
                if ($r.ExitCode -eq 0) { Add-XrResult -Area 'Start' -Check 'Quest 3' -Status 'PASS' -Detail "$pkg started" }
                else { Add-XrResult -Area 'Start' -Check 'Quest 3' -Status 'FAIL' -Detail ($r.StdOut + $r.StdErr) }
            }
            else { Add-XrResult -Area 'Start' -Check 'Quest 3' -Status 'BLOCKED' -Detail 'official WhatsApp app not installed - run scripts\DEPLOY_QUEST.ps1' }
        }
        elseif ($q) { Add-XrResult -Area 'Start' -Check 'Quest 3' -Status 'BLOCKED' -Detail "state=$($q.State) - allow USB debugging in the headset" }
        else { Add-XrResult -Area 'Start' -Check 'Quest 3' -Status 'INFO' -Detail 'not connected' }
    }
}

if (-not $any) {
    Write-Host ''
    Write-Host 'No device detected. Run scripts\DIAGNOSTICS.ps1 for a detailed analysis.' -ForegroundColor Yellow
    exit 2
}
