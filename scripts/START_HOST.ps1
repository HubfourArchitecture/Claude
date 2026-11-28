#requires -Version 5.1
<#
.SYNOPSIS
  Starts PC-side helper services.

.DESCRIPTION
  Mode Probe (default): serves tests\browser_probe on http://localhost:<port>/
  (loopback only - no firewall rule, no URL ACL, no admin rights needed).
  - Quest 3: with -Quest an `adb reverse tcp:<port> tcp:<port>` is set, so the
    Quest browser opens http://localhost:<port>/ as a secure context over USB.
    The reverse mapping is removed again when the server stops.
  - HoloLens 2: has no adb reverse; see docs\INSTALLATION.md (probe is optional there).
  Reports posted by the probe are written to logs\browser_probe_*.json.

  Mode Streaming: the Windows streaming host (variant C) is NOT implemented -
  see docs\ARCHITECTURE.md for why and which official alternatives were evaluated first.
#>
[CmdletBinding()]
param(
    [ValidateSet('Probe', 'Streaming')][string]$Mode = 'Probe',
    [int]$Port = 0,
    [switch]$Quest,
    [int]$MaxMinutes = 120
)

$ErrorActionPreference = 'Stop'
$modDir = Join-Path $PSScriptRoot '..\src\shared\powershell'
Import-Module (Join-Path $modDir 'WhatsAppXR.Common.psm1') -Force
Import-Module (Join-Path $modDir 'WhatsAppXR.Adb.psm1') -Force
$null = Initialize-XrLog -Name 'start_host'

if ($Mode -eq 'Streaming') {
    Add-XrResult -Area 'Host' -Check 'Streaming-Host (Variante C)' -Status 'NOT TESTED' -Detail 'Not implemented by decision. Use official alternatives first (Quest: Windows Mixed Reality Link; HoloLens: Edge web app). See docs\ARCHITECTURE.md.'
    exit 3
}

$cfg = Get-XrConfig
if ($Port -eq 0) { $Port = [int]$cfg.probe.port }
$root = Join-Path (Get-XrRoot) 'tests\browser_probe'
$logs = Join-Path (Get-XrRoot) 'logs'
$types = @{ '.html' = 'text/html; charset=utf-8'; '.js' = 'text/javascript; charset=utf-8'; '.svg' = 'image/svg+xml'; '.webmanifest' = 'application/manifest+json' }

$questSerial = $null
if ($Quest) {
    $q = Find-XrQuestDevice -Serial $cfg.metaquest3.adbSerial
    if ($q -and $q.State -eq 'device') {
        $r = Invoke-XrAdb -Serial $q.Serial -Arguments @('reverse', "tcp:$Port", "tcp:$Port")
        if ($r.ExitCode -eq 0) { $questSerial = $q.Serial; Add-XrResult -Area 'Host' -Check 'adb reverse' -Status 'PASS' -Detail "Quest: open http://localhost:$Port/ in the Quest browser" }
        else { Add-XrResult -Area 'Host' -Check 'adb reverse' -Status 'FAIL' -Detail $r.StdErr }
    }
    else { Add-XrResult -Area 'Host' -Check 'adb reverse' -Status 'BLOCKED' -Detail 'Quest not connected / not authorized' }
}

$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://localhost:$Port/")
$listener.Start()
Write-XrLog -Level OK -Message "Probe server: http://localhost:$Port/  (Ctrl+C to stop, auto-stop after $MaxMinutes min)"
$deadline = (Get-Date).AddMinutes($MaxMinutes)

try {
    while ($listener.IsListening -and (Get-Date) -lt $deadline) {
        $async = $listener.BeginGetContext($null, $null)
        while (-not $async.AsyncWaitHandle.WaitOne(500)) { if ((Get-Date) -ge $deadline) { break } }
        if (-not $async.IsCompleted) { break }
        $ctx = $listener.EndGetContext($async)
        $req = $ctx.Request
        $res = $ctx.Response
        try {
            $path = $req.Url.AbsolutePath
            if ($path -eq '/ws' -and $req.IsWebSocketRequest) {
                $wsCtx = $ctx.AcceptWebSocketAsync($null).GetAwaiter().GetResult()
                $ws = $wsCtx.WebSocket
                $buf = New-Object byte[] 4096
                $seg = New-Object System.ArraySegment[byte] -ArgumentList @(, $buf)
                $rcv = $ws.ReceiveAsync($seg, [Threading.CancellationToken]::None).GetAwaiter().GetResult()
                $out = New-Object System.ArraySegment[byte] -ArgumentList @($buf, 0, $rcv.Count)
                $ws.SendAsync($out, [Net.WebSockets.WebSocketMessageType]::Text, $true, [Threading.CancellationToken]::None).GetAwaiter().GetResult()
                $ws.CloseAsync([Net.WebSockets.WebSocketCloseStatus]::NormalClosure, 'done', [Threading.CancellationToken]::None).GetAwaiter().GetResult()
                continue
            }
            if ($req.HttpMethod -eq 'POST' -and $path -eq '/report') {
                $reader = New-Object IO.StreamReader($req.InputStream, [Text.Encoding]::UTF8)
                $body = $reader.ReadToEnd()
                $null = $body | ConvertFrom-Json
                $file = Join-Path $logs ("browser_probe_{0}.json" -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
                Set-Content -Path $file -Value $body -Encoding UTF8
                Write-XrLog -Level OK -Message "Probe report saved: $file"
                $res.StatusCode = 204
                continue
            }
            if ($path -eq '/') { $path = '/index.html' }
            $rel = $path.TrimStart('/') -replace '/', '\'
            $file = [IO.Path]::GetFullPath((Join-Path $root $rel))
            if (-not $file.StartsWith($root, [StringComparison]::OrdinalIgnoreCase) -or -not (Test-Path $file -PathType Leaf) -or $file -like '*.mjs') {
                $res.StatusCode = 404
                continue
            }
            $ext = [IO.Path]::GetExtension($file)
            $ct = 'application/octet-stream'
            if ($types.ContainsKey($ext)) { $ct = $types[$ext] }
            $bytes = [IO.File]::ReadAllBytes($file)
            $res.ContentType = $ct
            $res.Headers['Cache-Control'] = 'no-store'
            $res.OutputStream.Write($bytes, 0, $bytes.Length)
        }
        catch {
            Write-XrLog -Level WARN -Message ("Request error: {0}" -f $_.Exception.Message)
            try { $res.StatusCode = 500 } catch { }
        }
        finally {
            try { $res.Close() } catch { }
        }
    }
}
finally {
    $listener.Stop()
    $listener.Close()
    if ($questSerial) { $null = Invoke-XrAdb -Serial $questSerial -Arguments @('reverse', '--remove', "tcp:$Port"); Write-XrLog -Message 'adb reverse removed' }
    Write-XrLog -Message 'Probe server stopped'
}
