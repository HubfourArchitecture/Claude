#requires -Version 5.1
<# Runs all platform builds. Each build script exits 0 when its platform needs no build (variant A). #>
[CmdletBinding()]
param([string]$CertificateThumbprint)
$ErrorActionPreference = 'Stop'
$failed = @()
& (Join-Path $PSScriptRoot 'BUILD_HOLOLENS.ps1') -CertificateThumbprint $CertificateThumbprint
if ($LASTEXITCODE -ne 0 -and $null -ne $LASTEXITCODE) { $failed += 'HoloLens' }
& (Join-Path $PSScriptRoot 'BUILD_QUEST.ps1')
if ($LASTEXITCODE -ne 0 -and $null -ne $LASTEXITCODE) { $failed += 'Quest' }
if ($failed.Count -gt 0) { Write-Host ("Build failed: {0}" -f ($failed -join ', ')) -ForegroundColor Red; exit 1 }
Write-Host 'All builds finished (see logs\).' -ForegroundColor Green
