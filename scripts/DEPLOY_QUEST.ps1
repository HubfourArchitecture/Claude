#requires -Version 5.1
<#
.SYNOPSIS
  Deploys to the Meta Quest 3 via adb.

.DESCRIPTION
  - If build\metaquest3 contains an APK (variant B): adb install -r, launch,
    filtered logcat check (lifecycle/crash lines of our package only).
  - Otherwise (variant A, current decision): check that the official WhatsApp app
    is installed. If not, the Horizon Store page is opened on the headset -
    installation itself is done by the user in the official store.
    No APK from any other source is ever installed.
#>
[CmdletBinding()]
param([string]$Serial, [string]$OwnPackage = 'at.hubfour.whatsappxr')

$ErrorActionPreference = 'Stop'
$modDir = Join-Path $PSScriptRoot '..\src\shared\powershell'
Import-Module (Join-Path $modDir 'WhatsAppXR.Common.psm1') -Force
Import-Module (Join-Path $modDir 'WhatsAppXR.Adb.psm1') -Force
$null = Initialize-XrLog -Name 'deploy_quest'
$cfg = Get-XrConfig
if (-not $Serial) { $Serial = $cfg.metaquest3.adbSerial }

if (-not (Get-XrAdbPath)) { Add-XrResult -Area 'Deploy Quest' -Check 'ADB' -Status 'BLOCKED' -Detail 'adb missing (scripts\SETUP.ps1 -Install)'; $null = Export-XrReport -Name 'deploy_quest'; exit 2 }
$q = Find-XrQuestDevice -Serial $Serial
if (-not $q -or $q.State -ne 'device') {
    $st = 'not connected'
    if ($q) { $st = $q.State }
    Add-XrResult -Area 'Deploy Quest' -Check 'Geraet' -Status 'BLOCKED' -Detail "Quest $st - connect USB-C and allow USB debugging in the headset"
    $null = Export-XrReport -Name 'deploy_quest'; exit 2
}
Add-XrResult -Area 'Deploy Quest' -Check 'Geraet' -Status 'PASS' -Detail ("{0} {1}" -f $q.Model, (Hide-XrSerial $q.Serial))

$apk = $null
$apkDir = Join-Path (Get-XrRoot) 'build\metaquest3'
if (Test-Path $apkDir) { $apk = Get-ChildItem $apkDir -Filter '*.apk' | Where-Object { $_.Name -notmatch 'unsigned' } | Sort-Object LastWriteTime -Descending | Select-Object -First 1 }

if ($apk) {
    $r = Invoke-XrAdb -Serial $q.Serial -Arguments @('install', '-r', $apk.FullName) -TimeoutSeconds 180
    if ($r.ExitCode -ne 0 -or $r.StdOut -notmatch 'Success') {
        Add-XrResult -Area 'Deploy Quest' -Check 'Installation' -Status 'FAIL' -Detail ($r.StdOut + ' ' + $r.StdErr)
        $null = Export-XrReport -Name 'deploy_quest'; exit 1
    }
    Add-XrResult -Area 'Deploy Quest' -Check 'Installation' -Status 'PASS' -Detail $apk.Name
    $null = Invoke-XrAdb -Serial $q.Serial -Arguments @('logcat', '-c')
    $start = Start-XrAndroidApp -Serial $q.Serial -Package $OwnPackage
    if ($start.ExitCode -eq 0 -and $start.StdOut -notmatch '(?i)error') { Add-XrResult -Area 'Deploy Quest' -Check 'Anwendungsstart' -Status 'PASS' -Detail $OwnPackage }
    else { Add-XrResult -Area 'Deploy Quest' -Check 'Anwendungsstart' -Status 'FAIL' -Detail ($start.StdOut + $start.StdErr) }
    Start-Sleep -Seconds 8
    $lines = @(Get-XrPackageLogcat -Serial $q.Serial -Package $OwnPackage)
    $crash = @($lines | Where-Object { $_ -match '(?i)fatal|crash|anr|died' })
    if ($crash.Count -gt 0) { Add-XrResult -Area 'Deploy Quest' -Check 'Logcat' -Status 'FAIL' -Detail ($crash -join ' || ') }
    else { Add-XrResult -Area 'Deploy Quest' -Check 'Logcat (8 s nach Start)' -Status 'PASS' -Detail ("{0} lifecycle lines, no crash" -f $lines.Count) }
}
else {
    $wa = @(Find-XrAndroidPackages -Serial $q.Serial -Pattern '(?i)whatsapp')
    if ($wa.Count -gt 0) {
        Add-XrResult -Area 'Deploy Quest' -Check 'Offizielle WhatsApp-App' -Status 'PASS' -Detail ($wa -join ', ')
    }
    else {
        Add-XrResult -Area 'Deploy Quest' -Check 'Offizielle WhatsApp-App' -Status 'BLOCKED' -Detail 'not installed - opening Horizon Store page on the headset; install it there (user action).'
        $url = $cfg.metaquest3.whatsappStoreUrl
        $null = Invoke-XrAdb -Serial $q.Serial -Arguments @('shell', 'am', 'start', '-a', 'android.intent.action.VIEW', '-d', $url)
    }
}
$null = Export-XrReport -Name 'deploy_quest'
