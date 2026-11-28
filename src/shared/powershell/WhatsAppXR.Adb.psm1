#requires -Version 5.1
<#
  WhatsApp XR - Android Debug Bridge helpers for Meta Quest 3.

  Privacy: logcat is never captured unfiltered. Only ActivityManager / crash
  lines that mention a given package are kept (no notification or message text).
  Only documented adb / pm / am / cmd package commands are used.
#>

Set-StrictMode -Version 2.0

function Get-XrAdbPath {
    [CmdletBinding()] param()
    $cmd = Get-Command adb -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $candidates = @()
    foreach ($v in @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT)) { if ($v) { $candidates += (Join-Path $v 'platform-tools\adb.exe') } }
    if ($env:LOCALAPPDATA) {
        $candidates += (Join-Path $env:LOCALAPPDATA 'Android\Sdk\platform-tools\adb.exe')
        $candidates += (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links\adb.exe')
    }
    foreach ($c in $candidates) { if ($c -and (Test-Path $c)) { return $c } }
    return $null
}

function Invoke-XrAdb {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string[]]$Arguments, [string]$Serial, [int]$TimeoutSeconds = 30)
    $adb = Get-XrAdbPath
    if (-not $adb) { throw 'adb not found. Run scripts\SETUP.ps1 (Android platform-tools).' }
    $all = @()
    if ($Serial) { $all += @('-s', $Serial) }
    $all += $Arguments
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $adb
    $psi.Arguments = (($all | ForEach-Object { if ($_ -match '[\s"]') { '"' + ($_ -replace '"', '\"') + '"' } else { $_ } }) -join ' ')
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $p = [System.Diagnostics.Process]::Start($psi)
    $outTask = $p.StandardOutput.ReadToEndAsync()
    $errTask = $p.StandardError.ReadToEndAsync()
    if (-not $p.WaitForExit($TimeoutSeconds * 1000)) {
        try { $p.Kill() } catch { }
        return [pscustomobject]@{ ExitCode = -1; StdOut = ''; StdErr = "Timeout after $TimeoutSeconds s" }
    }
    return [pscustomobject]@{ ExitCode = $p.ExitCode; StdOut = $outTask.Result; StdErr = $errTask.Result }
}

function ConvertFrom-XrAdbDevices {
    <# Parses `adb devices -l` output. Pure function (unit tested). #>
    [CmdletBinding()] param([AllowEmptyString()][string]$Text)
    $result = @()
    foreach ($line in ($Text -split "`r?`n")) {
        $l = $line.Trim()
        if (-not $l -or $l -like 'List of devices*' -or $l -like '*daemon*') { continue }
        $m = [regex]::Match($l, '^(\S+)\s+(device|unauthorized|offline|no permissions|recovery|sideload|bootloader|authorizing)\b(.*)$')
        if (-not $m.Success) { continue }
        $props = @{}
        foreach ($kv in [regex]::Matches($m.Groups[3].Value, '(\w+):(\S+)')) { $props[$kv.Groups[1].Value] = $kv.Groups[2].Value }
        $result += [pscustomobject]@{
            Serial      = $m.Groups[1].Value
            State       = $m.Groups[2].Value
            Model       = $props['model']
            Product     = $props['product']
            Device      = $props['device']
            TransportId = $props['transport_id']
            Usb         = $props['usb']
        }
    }
    return $result
}

function ConvertFrom-XrGetprop {
    <# Parses `getprop` output lines "[key]: [value]". Pure function. #>
    [CmdletBinding()] param([AllowEmptyString()][string]$Text)
    $h = @{}
    foreach ($m in [regex]::Matches($Text, '(?m)^\[([^\]]+)\]:\s*\[([^\]]*)\]')) { $h[$m.Groups[1].Value] = $m.Groups[2].Value }
    return $h
}

function ConvertFrom-XrPackageList {
    <# Parses `pm list packages` output. Pure function. #>
    [CmdletBinding()] param([AllowEmptyString()][string]$Text)
    return @(($Text -split "`r?`n") | Where-Object { $_ -match '^package:' } | ForEach-Object { ($_ -replace '^package:', '').Trim() } | Where-Object { $_ })
}

function ConvertFrom-XrQueryActivities {
    <# Parses `cmd package query-activities --brief` output into component names. Pure function. #>
    [CmdletBinding()] param([AllowEmptyString()][string]$Text)
    return @(($Text -split "`r?`n") | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^[A-Za-z0-9_.]+/[A-Za-z0-9_.$]+$' })
}

function Get-XrAdbDevices {
    [CmdletBinding()] param()
    $r = Invoke-XrAdb -Arguments @('devices', '-l')
    return (ConvertFrom-XrAdbDevices -Text $r.StdOut)
}

function Find-XrQuestDevice {
    <# Returns the first adb device that looks like a Meta Quest (model contains Quest/eureka/panther), or the only device. #>
    [CmdletBinding()] param([string]$Serial)
    $devs = @(Get-XrAdbDevices)
    if ($Serial) { return ($devs | Where-Object { $_.Serial -eq $Serial } | Select-Object -First 1) }
    $q = @($devs | Where-Object { "$($_.Model) $($_.Product) $($_.Device)" -match '(?i)quest|eureka|panther|hollywood|seacliff' })
    if ($q.Count -gt 0) { return $q[0] }
    if ($devs.Count -eq 1) { return $devs[0] }
    return $null
}

function Get-XrAndroidProps {
    [CmdletBinding()] param([Parameter(Mandatory = $true)][string]$Serial)
    $r = Invoke-XrAdb -Serial $Serial -Arguments @('shell', 'getprop')
    $all = ConvertFrom-XrGetprop -Text $r.StdOut
    $keep = [ordered]@{}
    $whitelist = @('ro.product.model', 'ro.product.manufacturer', 'ro.product.device', 'ro.product.cpu.abi', 'ro.product.cpu.abilist',
        'ro.build.version.release', 'ro.build.version.sdk', 'ro.build.version.security_patch', 'ro.build.display.id',
        'ro.build.version.incremental', 'ro.build.type', 'ro.debuggable', 'persist.sys.locale')
    foreach ($k in $whitelist) { if ($all.ContainsKey($k)) { $keep[$k] = $all[$k] } }
    # Horizon OS specific keys (names vary by release) - keep only version-like keys
    foreach ($k in ($all.Keys | Sort-Object)) {
        if ($k -match '(?i)(vros|oculus|horizon|ovr).*(version|build|release)' -and -not $keep.Contains($k)) { $keep[$k] = $all[$k] }
    }
    return $keep
}

function Find-XrAndroidPackages {
    [CmdletBinding()] param([Parameter(Mandatory = $true)][string]$Serial, [Parameter(Mandatory = $true)][string]$Pattern)
    $r = Invoke-XrAdb -Serial $Serial -Arguments @('shell', 'pm', 'list', 'packages')
    return @(ConvertFrom-XrPackageList -Text $r.StdOut | Where-Object { $_ -match $Pattern })
}

function Get-XrIntentHandlers {
    <# Which activities handle a given intent (documented `cmd package query-activities`). #>
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Serial, [Parameter(Mandatory = $true)][string]$Action, [string]$Data, [string]$MimeType)
    $a = @('shell', 'cmd', 'package', 'query-activities', '--brief', '-a', $Action)
    if ($Data) { $a += @('-d', $Data) }
    if ($MimeType) { $a += @('-t', $MimeType) }
    $r = Invoke-XrAdb -Serial $Serial -Arguments $a
    return @(ConvertFrom-XrQueryActivities -Text $r.StdOut)
}

function Start-XrAndroidApp {
    [CmdletBinding()] param([Parameter(Mandatory = $true)][string]$Serial, [Parameter(Mandatory = $true)][string]$Package)
    $r = Invoke-XrAdb -Serial $Serial -Arguments @('shell', 'cmd', 'package', 'resolve-activity', '--brief', '-c', 'android.intent.category.LAUNCHER', $Package)
    $comp = @(ConvertFrom-XrQueryActivities -Text $r.StdOut) | Select-Object -Last 1
    if (-not $comp) { throw "No launcher activity found for $Package" }
    return (Invoke-XrAdb -Serial $Serial -Arguments @('shell', 'am', 'start', '-n', $comp))
}

function Get-XrPackageLogcat {
    <# Returns only lifecycle/crash lines mentioning the package. Never message content. #>
    [CmdletBinding()] param([Parameter(Mandatory = $true)][string]$Serial, [Parameter(Mandatory = $true)][string]$Package, [int]$Lines = 2000)
    $r = Invoke-XrAdb -Serial $Serial -Arguments @('logcat', '-d', '-t', "$Lines", '-v', 'time', 'ActivityManager:I', 'ActivityTaskManager:I', 'AndroidRuntime:E', '*:S')
    $esc = [regex]::Escape($Package)
    return @(($r.StdOut -split "`r?`n") | Where-Object { $_ -match $esc -and $_ -match '(?i)(start|displayed|died|crash|fatal|anr|killing|process)' })
}

Export-ModuleMember -Function Get-XrAdbPath, Invoke-XrAdb, ConvertFrom-XrAdbDevices, ConvertFrom-XrGetprop, ConvertFrom-XrPackageList, ConvertFrom-XrQueryActivities, Get-XrAdbDevices, Find-XrQuestDevice, Get-XrAndroidProps, Find-XrAndroidPackages, Get-XrIntentHandlers, Start-XrAndroidApp, Get-XrPackageLogcat
