#requires -Version 5.1
<#
.SYNOPSIS
  Builds the Quest 3 companion APK (variant B) - IF one exists.

.DESCRIPTION
  Current architecture decision (docs/ARCHITECTURE.md): variant A = official
  WhatsApp app from the Meta Horizon Store. That needs no build.
  As soon as a Gradle project exists under src\metaquest3\app (gradlew.bat),
  this script runs `gradlew assembleRelease` and copies the APK to build\metaquest3\.
  Signing keys are read from environment variables / a keystore OUTSIDE the repo.
#>
[CmdletBinding()]
param([string]$Task = 'assembleRelease')

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..\src\shared\powershell\WhatsAppXR.Common.psm1') -Force
$null = Initialize-XrLog -Name 'build_quest'
$root = Get-XrRoot
$appDir = Join-Path $root 'src\metaquest3\app'
$gradlew = Join-Path $appDir 'gradlew.bat'

if (-not (Test-Path $gradlew)) {
    Add-XrResult -Area 'Build Quest' -Check 'Projekt' -Status 'INFO' -Detail 'No Gradle project in src\metaquest3\app - variant A (official WhatsApp app) needs no build.'
    $null = Export-XrReport -Name 'build_quest'
    exit 0
}
Push-Location $appDir
try {
    & $gradlew $Task --no-daemon
    $code = $LASTEXITCODE
}
finally { Pop-Location }
if ($code -ne 0) { Add-XrResult -Area 'Build Quest' -Check 'Gradle' -Status 'FAIL' -Detail "exit $code"; $null = Export-XrReport -Name 'build_quest'; exit $code }
$dest = Join-Path $root 'build\metaquest3'
New-Item -ItemType Directory -Force -Path $dest | Out-Null
$apks = @(Get-ChildItem (Join-Path $appDir 'app\build\outputs\apk') -Recurse -Filter '*.apk' -ErrorAction SilentlyContinue)
foreach ($a in $apks) { Copy-Item $a.FullName $dest -Force }
Add-XrResult -Area 'Build Quest' -Check 'APK' -Status 'PASS' -Detail (($apks | ForEach-Object Name) -join ', ')
$null = Export-XrReport -Name 'build_quest'
