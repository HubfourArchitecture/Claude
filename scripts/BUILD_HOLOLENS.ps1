#requires -Version 5.1
<#
.SYNOPSIS
  Builds the HoloLens 2 app (variant B) as ARM64 sideload package - IF one exists.

.DESCRIPTION
  Current architecture decision (docs/ARCHITECTURE.md): variant A = WhatsApp Web
  in the preinstalled Microsoft Edge, installed as web app. That needs no build.
  As soon as a UWP project is placed under src\hololens2\app (*.sln or *.csproj),
  this script builds it with MSBuild:
    Platform=ARM64, Configuration=Release, UapAppxPackageBuildMode=SideloadOnly
  Output: build\hololens2\
  Signing: a certificate thumbprint must be passed (-CertificateThumbprint);
  no certificate is created silently and no .pfx is ever written into the repo.
#>
[CmdletBinding()]
param([string]$CertificateThumbprint, [string]$Configuration = 'Release')

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..\src\shared\powershell\WhatsAppXR.Common.psm1') -Force
$null = Initialize-XrLog -Name 'build_hololens'
$root = Get-XrRoot
$appDir = Join-Path $root 'src\hololens2\app'

$proj = $null
if (Test-Path $appDir) {
    $proj = Get-ChildItem $appDir -Recurse -Include '*.sln' | Select-Object -First 1
    if (-not $proj) { $proj = Get-ChildItem $appDir -Recurse -Include '*.csproj' | Select-Object -First 1 }
}
if (-not $proj) {
    Add-XrResult -Area 'Build HoloLens' -Check 'Projekt' -Status 'INFO' -Detail 'No UWP project in src\hololens2\app - variant A (Edge web app) needs no build.'
    $null = Export-XrReport -Name 'build_hololens'
    exit 0
}

$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
if (-not (Test-Path $vswhere)) { Add-XrResult -Area 'Build HoloLens' -Check 'MSBuild' -Status 'BLOCKED' -Detail 'Visual Studio not installed'; exit 2 }
$msbuild = @(& $vswhere -latest -prerelease -requires Microsoft.Component.MSBuild -find 'MSBuild\**\Bin\MSBuild.exe') | Select-Object -First 1
if (-not $msbuild) { Add-XrResult -Area 'Build HoloLens' -Check 'MSBuild' -Status 'BLOCKED' -Detail 'MSBuild not found'; exit 2 }

$out = Join-Path $root 'build\hololens2\'
$msbArgs = @($proj.FullName, '/restore', '/m', "/p:Configuration=$Configuration", '/p:Platform=ARM64',
    '/p:AppxBundle=Never', '/p:UapAppxPackageBuildMode=SideloadOnly', "/p:AppxPackageDir=$out", '/p:GenerateAppxPackageOnBuild=true', '/v:minimal')
if ($CertificateThumbprint) { $msbArgs += @('/p:AppxPackageSigningEnabled=true', "/p:PackageCertificateThumbprint=$CertificateThumbprint") }
else { Write-XrLog -Level WARN -Message 'No -CertificateThumbprint: package will only be signed if the project defines a certificate.' }

Write-XrLog -Message "MSBuild: $msbuild"
& $msbuild @msbArgs
if ($LASTEXITCODE -ne 0) { Add-XrResult -Area 'Build HoloLens' -Check 'MSBuild' -Status 'FAIL' -Detail "exit $LASTEXITCODE"; $null = Export-XrReport -Name 'build_hololens'; exit $LASTEXITCODE }
$pkgs = @(Get-ChildItem $out -Recurse -Include '*.msix', '*.appx', '*.msixbundle', '*.appxbundle' -ErrorAction SilentlyContinue)
Add-XrResult -Area 'Build HoloLens' -Check 'Pakete' -Status 'PASS' -Detail (($pkgs | ForEach-Object Name) -join ', ')
$null = Export-XrReport -Name 'build_hololens'
