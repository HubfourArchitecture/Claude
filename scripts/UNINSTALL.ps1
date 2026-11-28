#requires -Version 5.1
<#
.SYNOPSIS
  Removes everything THIS project installed - nothing else.

.DESCRIPTION
  - HoloLens 2: uninstalls packages named Hubfour.WhatsAppXR* via Device Portal.
  - Quest 3   : uninstalls the companion package (default at.hubfour.whatsappxr)
                and removes adb reverse mappings of the probe port.
  - PC        : optionally deletes logs\* and config\*.local.json (-PurgeLocal).
  Never touches WhatsApp, Microsoft Edge, the Edge web app or the WhatsApp account
  link - unlink that on the phone (WhatsApp > Linked devices) if desired.
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [switch]$SkipHoloLens,
    [switch]$SkipQuest,
    [switch]$PurgeLocal,
    [string]$QuestPackage = 'at.hubfour.whatsappxr',
    [pscredential]$Credential
)

$ErrorActionPreference = 'Stop'
$modDir = Join-Path $PSScriptRoot '..\src\shared\powershell'
Import-Module (Join-Path $modDir 'WhatsAppXR.Common.psm1') -Force
Import-Module (Join-Path $modDir 'WhatsAppXR.Wdp.psm1') -Force
Import-Module (Join-Path $modDir 'WhatsAppXR.Adb.psm1') -Force
. (Join-Path $PSScriptRoot '_HoloLensSession.ps1')
$null = Initialize-XrLog -Name 'uninstall'
$cfg = Get-XrConfig

if (-not $SkipHoloLens) {
    $s = $null
    try { $s = Open-XrHoloLensSession -Credential $Credential } catch { Add-XrResult -Area 'Uninstall' -Check 'HoloLens' -Status 'FAIL' -Detail $_.Exception.Message }
    if ($s) {
        $own = @(Find-XrWdpPackage -Session $s -Like 'Hubfour.WhatsAppXR*')
        if ($own.Count -eq 0) { Add-XrResult -Area 'Uninstall' -Check 'HoloLens' -Status 'INFO' -Detail 'no own package installed' }
        foreach ($p in $own) {
            if ($PSCmdlet.ShouldProcess($p.PackageFullName, 'Uninstall from HoloLens')) {
                $r = Remove-XrWdpPackage -Session $s -PackageFullName $p.PackageFullName -Confirm:$false
                if ($r.StatusCode -eq 200) { Add-XrResult -Area 'Uninstall' -Check "HoloLens $($p.Name)" -Status 'PASS' -Detail 'removed' }
                else { Add-XrResult -Area 'Uninstall' -Check "HoloLens $($p.Name)" -Status 'FAIL' -Detail "HTTP $($r.StatusCode) $($r.Error)" }
            }
        }
        $s.Client.Dispose()
    }
    elseif (-not $Credential) { Add-XrResult -Area 'Uninstall' -Check 'HoloLens' -Status 'BLOCKED' -Detail 'not reachable' }
}

if (-not $SkipQuest -and (Get-XrAdbPath)) {
    $q = Find-XrQuestDevice -Serial $cfg.metaquest3.adbSerial
    if ($q -and $q.State -eq 'device') {
        $pk = @(Find-XrAndroidPackages -Serial $q.Serial -Pattern ('^' + [regex]::Escape($QuestPackage) + '$'))
        if ($pk.Count -gt 0 -and $PSCmdlet.ShouldProcess($QuestPackage, 'adb uninstall')) {
            $r = Invoke-XrAdb -Serial $q.Serial -Arguments @('uninstall', $QuestPackage)
            if ($r.StdOut -match 'Success') { Add-XrResult -Area 'Uninstall' -Check "Quest $QuestPackage" -Status 'PASS' -Detail 'removed' }
            else { Add-XrResult -Area 'Uninstall' -Check "Quest $QuestPackage" -Status 'FAIL' -Detail ($r.StdOut + $r.StdErr) }
        }
        else { Add-XrResult -Area 'Uninstall' -Check 'Quest' -Status 'INFO' -Detail 'companion not installed' }
        $null = Invoke-XrAdb -Serial $q.Serial -Arguments @('reverse', '--remove', "tcp:$($cfg.probe.port)")
    }
    else { Add-XrResult -Area 'Uninstall' -Check 'Quest' -Status 'BLOCKED' -Detail 'not connected' }
}

if ($PurgeLocal) {
    $root = Get-XrRoot
    if ($PSCmdlet.ShouldProcess('logs\* and config\*.local.json', 'Delete')) {
        Get-ChildItem (Join-Path $root 'logs') -File | Where-Object { $_.Name -ne '.gitkeep' -and $_.Name -notlike 'uninstall_*' } | Remove-Item -Force -ErrorAction SilentlyContinue
        Get-ChildItem (Join-Path $root 'config') -Filter '*.local.json' | Remove-Item -Force
        Write-XrLog -Level OK -Message 'Local logs and device config removed'
    }
}
$null = Export-XrReport -Name 'uninstall'
