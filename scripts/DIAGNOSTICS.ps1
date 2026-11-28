#requires -Version 5.1
<#
.SYNOPSIS
  Phase 1 - read-only system analysis of the Windows PC, HoloLens 2 and Meta Quest 3.

.DESCRIPTION
  Changes nothing on the PC or the devices. Writes logs\diagnostics_<stamp>.log/.json/.md.
  HoloLens: Device Portal over USB (UsbNcm 169.254.x.x, recommended) or legacy
  IpOverUsb (127.0.0.1:10443 / :10080), or an explicit address.
  Quest: adb devices -l, getprop (whitelisted keys), packages, intent handlers.

.EXAMPLE
  .\scripts\DIAGNOSTICS.ps1
  .\scripts\DIAGNOSTICS.ps1 -HoloLensAddress 169.254.84.12
  .\scripts\DIAGNOSTICS.ps1 -SkipHoloLens
#>
[CmdletBinding()]
param(
    [string]$HoloLensAddress,
    [pscredential]$Credential,
    [switch]$SkipPc,
    [switch]$SkipHoloLens,
    [switch]$SkipQuest,
    [switch]$NonInteractive
)

$ErrorActionPreference = 'Stop'
$modDir = Join-Path $PSScriptRoot '..\src\shared\powershell'
Import-Module (Join-Path $modDir 'WhatsAppXR.Common.psm1') -Force
Import-Module (Join-Path $modDir 'WhatsAppXR.Wdp.psm1') -Force
Import-Module (Join-Path $modDir 'WhatsAppXR.Adb.psm1') -Force

$null = Initialize-XrLog -Name 'diagnostics'
$cfg = Get-XrConfig
$facts = @{}

function Get-RegValue($Path, $Name) {
    try { return (Get-ItemProperty -Path $Path -Name $Name -ErrorAction Stop).$Name } catch { return $null }
}

# ------------------------------------------------------------------ PC
if (-not $SkipPc) {
    Write-XrLog -Message '=== Windows PC ==='
    if (-not (Test-XrWindows)) {
        Add-XrResult -Area 'PC' -Check 'Windows' -Status 'BLOCKED' -Detail 'Not running on Windows - PC checks skipped.'
    }
    else {
        $os = Get-CimInstance Win32_OperatingSystem
        $build = [int]$os.BuildNumber
        $ubr = Get-RegValue 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' 'UBR'
        $disp = Get-RegValue 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' 'DisplayVersion'
        $facts.pcOs = "$($os.Caption) $disp build $build.$ubr $($os.OSArchitecture)"
        Add-XrResult -Area 'PC' -Check 'Betriebssystem' -Status 'INFO' -Detail $facts.pcOs
        # Windows 11 22H2 = build 22621 (requirement of Mixed Reality Link for Quest 3)
        # Server editions share build numbers with Windows 11 but are not supported by Mixed Reality Link
        $isClient11 = ($os.ProductType -eq 1) -and ($os.Caption -match 'Windows 11')
        if ($isClient11 -and $build -ge 22621) { Add-XrResult -Area 'PC' -Check 'Windows 11 >= 22H2 (Mixed Reality Link)' -Status 'PASS' -Detail "build $build" }
        elseif (-not $isClient11) { Add-XrResult -Area 'PC' -Check 'Windows 11 >= 22H2 (Mixed Reality Link)' -Status 'FAIL' -Detail ("not a Windows 11 client edition: {0}" -f $os.Caption) }
        else { Add-XrResult -Area 'PC' -Check 'Windows 11 >= 22H2 (Mixed Reality Link)' -Status 'FAIL' -Detail "build $build" }
        Add-XrResult -Area 'PC' -Check 'PowerShell' -Status 'INFO' -Detail ("{0} {1}" -f $PSVersionTable.PSVersion, $PSVersionTable.PSEdition)

        $dev = Get-RegValue 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock' 'AllowDevelopmentWithoutDevLicense'
        if ($dev -eq 1) { Add-XrResult -Area 'PC' -Check 'Entwicklermodus' -Status 'PASS' -Detail 'enabled' }
        else { Add-XrResult -Area 'PC' -Check 'Entwicklermodus' -Status 'WARN' -Detail 'not enabled (only needed for own UWP builds)' }

        $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
        if (Test-Path $vswhere) {
            $vs = @(& $vswhere -all -prerelease -format json | ConvertFrom-Json)
            if ($vs.Count -eq 0) { Add-XrResult -Area 'PC' -Check 'Visual Studio' -Status 'FAIL' -Detail 'vswhere found no installation' }
            foreach ($i in $vs) { Add-XrResult -Area 'PC' -Check 'Visual Studio' -Status 'INFO' -Detail ("{0} {1}" -f $i.displayName, $i.installationVersion) }
            $uwp = @(& $vswhere -all -prerelease -requires Microsoft.VisualStudio.Workload.Universal -property installationPath)
            if ($uwp.Count -gt 0) { Add-XrResult -Area 'PC' -Check 'VS Workload UWP' -Status 'PASS' -Detail 'installed' }
            else { Add-XrResult -Area 'PC' -Check 'VS Workload UWP' -Status 'WARN' -Detail 'missing (only needed for variant B)' }
            $msb = @(& $vswhere -latest -prerelease -requires Microsoft.Component.MSBuild -find 'MSBuild\**\Bin\MSBuild.exe')
            if ($msb.Count -gt 0) { Add-XrResult -Area 'PC' -Check 'MSBuild' -Status 'PASS' -Detail $msb[0]; $facts.msbuild = $msb[0] }
            else { Add-XrResult -Area 'PC' -Check 'MSBuild' -Status 'WARN' -Detail 'not found' }
        }
        else { Add-XrResult -Area 'PC' -Check 'Visual Studio' -Status 'WARN' -Detail 'not installed (vswhere missing) - only needed for variant B' }

        $kits = Get-RegValue 'HKLM:\SOFTWARE\Microsoft\Windows Kits\Installed Roots' 'KitsRoot10'
        if ($kits -and (Test-Path (Join-Path $kits 'Include'))) {
            $sdks = @(Get-ChildItem (Join-Path $kits 'Include') -Directory | Where-Object { $_.Name -match '^10\.' } | ForEach-Object Name | Sort-Object)
            Add-XrResult -Area 'PC' -Check 'Windows SDK' -Status 'INFO' -Detail ($sdks -join ', ')
            $wadc = Get-ChildItem (Join-Path $kits 'bin') -Recurse -Filter 'WinAppDeployCmd.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($wadc) { $facts.winAppDeployCmd = $wadc.FullName; Add-XrResult -Area 'PC' -Check 'WinAppDeployCmd' -Status 'PASS' -Detail $wadc.FullName }
        }
        else { Add-XrResult -Area 'PC' -Check 'Windows SDK' -Status 'WARN' -Detail 'no Windows 10/11 SDK found' }

        $codeSign = @(Get-ChildItem Cert:\CurrentUser\My -CodeSigningCert -ErrorAction SilentlyContinue)
        if ($codeSign.Count -eq 0) { Add-XrResult -Area 'PC' -Check 'Code-Signing-Zertifikate' -Status 'INFO' -Detail 'none in CurrentUser\My' }
        foreach ($c in $codeSign) {
            Add-XrResult -Area 'PC' -Check 'Code-Signing-Zertifikat' -Status 'INFO' -Detail ("{0} valid until {1:yyyy-MM-dd} privateKey={2}" -f $c.Subject, $c.NotAfter, $c.HasPrivateKey)
        }

        $edge = Get-RegValue 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\Clients\{56EB18F8-B008-4CBD-B6D2-8C97FE7E9062}' 'pv'
        Add-XrResult -Area 'PC' -Check 'Microsoft Edge' -Status 'INFO' -Detail ([string]$edge)
        $wv2 = Get-RegValue 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}' 'pv'
        Add-XrResult -Area 'PC' -Check 'WebView2 Runtime' -Status 'INFO' -Detail ([string]$wv2)

        $wa = @(Get-AppxPackage -Name '*WhatsApp*' -ErrorAction SilentlyContinue)
        if ($wa.Count -gt 0) { foreach ($p in $wa) { Add-XrResult -Area 'PC' -Check 'WhatsApp Desktop' -Status 'INFO' -Detail ("{0} {1}" -f $p.Name, $p.Version) } }
        else { Add-XrResult -Area 'PC' -Check 'WhatsApp Desktop' -Status 'INFO' -Detail 'not installed (only relevant for streaming fallback)' }
        $mrl = @(Get-AppxPackage -Name '*MixedReality*' -ErrorAction SilentlyContinue)
        Add-XrResult -Area 'PC' -Check 'Mixed Reality Link / MR packages' -Status 'INFO' -Detail (($mrl | ForEach-Object { "$($_.Name) $($_.Version)" }) -join '; ')

        foreach ($tool in @('git', 'winget', 'java', 'pwsh')) {
            $cmd = Get-Command $tool -ErrorAction SilentlyContinue
            if ($cmd) { Add-XrResult -Area 'PC' -Check $tool -Status 'INFO' -Detail $cmd.Source }
            else { Add-XrResult -Area 'PC' -Check $tool -Status 'INFO' -Detail 'not found' }
        }

        $hlUsb = @(Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue | Where-Object { $_.FriendlyName -match '(?i)hololens|usbncm|ncm' })
        if ($hlUsb.Count -gt 0) { foreach ($d in $hlUsb) { Add-XrResult -Area 'PC' -Check 'USB-Geraet (HoloLens/UsbNcm)' -Status 'PASS' -Detail ("{0} [{1}] {2}" -f $d.FriendlyName, $d.Class, $d.Status) } }
        else { Add-XrResult -Area 'PC' -Check 'USB-Geraet (HoloLens/UsbNcm)' -Status 'FAIL' -Detail 'no HoloLens/UsbNcm PnP device present' }
        $ipOverUsb = Get-Service -Name 'IpOverUsbSvc' -ErrorAction SilentlyContinue
        if ($ipOverUsb) { Add-XrResult -Area 'PC' -Check 'IpOverUsb-Dienst (legacy)' -Status 'INFO' -Detail $ipOverUsb.Status }
        else { Add-XrResult -Area 'PC' -Check 'IpOverUsb-Dienst (legacy)' -Status 'INFO' -Detail 'not installed (expected; UsbNcm is the recommended path)' }
    }
}

# ------------------------------------------------------------------ HoloLens 2
if (-not $SkipHoloLens) {
    Write-XrLog -Message '=== HoloLens 2 (Windows Device Portal) ==='
    $addr = $HoloLensAddress
    if (-not $addr -and $cfg.hololens2.deviceAddress) { $addr = $cfg.hololens2.deviceAddress }
    $uris = @(Get-XrHoloLensCandidateUris -Address $addr -IncludeLegacy:([bool]$cfg.hololens2.allowLegacyIpOverUsbProbe))
    $found = $null
    foreach ($u in $uris) {
        $p = Test-XrWdpEndpoint -BaseUri $u
        if ($p.Reachable) {
            $d = "HTTP $($p.StatusCode)"
            if ($p.CertSha256) { $d += " cert SHA-256 $($p.CertSha256) ($($p.CertSubject))" }
            Add-XrResult -Area 'HoloLens 2' -Check "Device Portal erreichbar: $u" -Status 'PASS' -Detail $d
            if (-not $found -and $u -like 'https://*') { $found = $u }
            elseif (-not $found) { Add-XrResult -Area 'HoloLens 2' -Check 'Unverschluesselter Endpunkt' -Status 'WARN' -Detail "$u answers via HTTP; credentials will not be sent there" }
        }
        else {
            Add-XrResult -Area 'HoloLens 2' -Check "Device Portal: $u" -Status 'INFO' -Detail ("not reachable ({0} {1})" -f $p.ErrorKind, $p.Error)
        }
    }
    if (-not $found) {
        Add-XrResult -Area 'HoloLens 2' -Check 'Device Portal' -Status 'BLOCKED' -Detail 'No HTTPS endpoint reachable. Check: USB cable, device unlocked, Settings > Update & Security > For developers: Developer Mode + Device Portal + Device discovery ON; then pass -HoloLensAddress (Ethernet/UsbNcm IP shown there).'
    }
    else {
        $facts.hololensWdp = $found
        $cred = $Credential
        if (-not $cred -and -not $NonInteractive) { $cred = Get-Credential -Message "Device Portal user/password for $found (memory only, not stored)" }
        if (-not $cred) {
            Add-XrResult -Area 'HoloLens 2' -Check 'Authentifizierung' -Status 'BLOCKED' -Detail 'No credentials supplied (-NonInteractive).'
        }
        else {
            try {
                $s = Connect-XrWdp -BaseUri $found -Credential $cred -PinnedSha256 $cfg.hololens2.pinnedCertSha256 -Interactive:(-not $NonInteractive)
                if ($s.PinnedSha256 -and $s.PinnedSha256 -ne $cfg.hololens2.pinnedCertSha256) {
                    Save-XrLocalConfigValue -Section 'hololens2' -Key 'pinnedCertSha256' -Value $s.PinnedSha256
                    Save-XrLocalConfigValue -Section 'hololens2' -Key 'deviceAddress' -Value $found
                }
                Add-XrResult -Area 'HoloLens 2' -Check 'Authentifizierung' -Status 'PASS' -Detail 'pinned TLS + credentials accepted'
                Add-XrResult -Area 'HoloLens 2' -Check 'Entwicklermodus / Device Portal' -Status 'PASS' -Detail 'Device Portal answers authenticated requests'
                $oi = $s.OsInfo
                $facts.hololensOs = "$($oi.OsEdition) $($oi.OsVersion) $($oi.Platform)"
                Add-XrResult -Area 'HoloLens 2' -Check 'OS / Firmware' -Status 'INFO' -Detail $facts.hololensOs
                try {
                    $fam = Invoke-XrWdp -Session $s -Path '/api/os/devicefamily'
                    Add-XrResult -Area 'HoloLens 2' -Check 'Geraetefamilie' -Status 'INFO' -Detail ([string]$fam.DeviceType)
                } catch { Add-XrResult -Area 'HoloLens 2' -Check 'Geraetefamilie' -Status 'WARN' -Detail $_.Exception.Message }
                if ($oi.OsVersion -match '(?i)arm64|arm') { Add-XrResult -Area 'HoloLens 2' -Check 'ARM64' -Status 'PASS' -Detail $oi.OsVersion }
                else { Add-XrResult -Area 'HoloLens 2' -Check 'ARM64' -Status 'INFO' -Detail "architecture not in OsVersion string: $($oi.OsVersion)" }
                try {
                    $bat = Invoke-XrWdp -Session $s -Path '/api/power/battery'
                    $pct = if ($bat.MaximumCapacity) { [math]::Round(100 * $bat.RemainingCapacity / $bat.MaximumCapacity) } else { '?' }
                    Add-XrResult -Area 'HoloLens 2' -Check 'Akku' -Status 'INFO' -Detail ("{0}% charging={1}" -f $pct, $bat.Charging)
                } catch { Add-XrResult -Area 'HoloLens 2' -Check 'Akku' -Status 'WARN' -Detail $_.Exception.Message }

                $pkgs = @(Get-XrWdpPackages -Session $s)
                Add-XrResult -Area 'HoloLens 2' -Check 'Installierte Pakete' -Status 'INFO' -Detail ("{0} packages" -f $pkgs.Count)
                $edgePk = @($pkgs | Where-Object { $_.Name -like 'Microsoft.MicrosoftEdge*' })
                if ($edgePk.Count -gt 0) { foreach ($e in $edgePk) { Add-XrResult -Area 'HoloLens 2' -Check 'Microsoft Edge' -Status 'PASS' -Detail ("{0} {1}" -f $e.Name, (Format-XrPackageVersion $e.Version)) } }
                else { Add-XrResult -Area 'HoloLens 2' -Check 'Microsoft Edge' -Status 'FAIL' -Detail 'no Microsoft.MicrosoftEdge* package found' }
                $wv = @($pkgs | Where-Object { $_.Name -match '(?i)webview' })
                Add-XrResult -Area 'HoloLens 2' -Check 'WebView-Komponenten' -Status 'INFO' -Detail ((@($wv | ForEach-Object { "$($_.Name) $(Format-XrPackageVersion $_.Version)" }) -join '; ') + ' (WebView2 on HoloLens 2: not to be used as foundation, see COMPATIBILITY.md)')
                $waPk = @($pkgs | Where-Object { $_.Name -match '(?i)whatsapp' -or $_.PackageFullName -match '(?i)whatsapp' })
                Add-XrResult -Area 'HoloLens 2' -Check 'Installierte WhatsApp-/Web-App-Pakete' -Status 'INFO' -Detail ((@($waPk | ForEach-Object { $_.PackageFullName }) -join '; '))
                $own = @($pkgs | Where-Object { $_.Name -like 'Hubfour.WhatsAppXR*' })
                Add-XrResult -Area 'HoloLens 2' -Check 'Eigene App installiert' -Status 'INFO' -Detail ((@($own | ForEach-Object { $_.PackageFullName }) -join '; '))
                $s.Client.Dispose()
            }
            catch {
                Add-XrResult -Area 'HoloLens 2' -Check 'Device Portal Sitzung' -Status 'FAIL' -Detail $_.Exception.Message
            }
        }
    }
}

# ------------------------------------------------------------------ Meta Quest 3
if (-not $SkipQuest) {
    Write-XrLog -Message '=== Meta Quest 3 (adb) ==='
    $adb = Get-XrAdbPath
    if (-not $adb) {
        Add-XrResult -Area 'Quest 3' -Check 'ADB' -Status 'BLOCKED' -Detail 'adb not found - run scripts\SETUP.ps1'
    }
    else {
        $ver = (Invoke-XrAdb -Arguments @('version')).StdOut -split "`r?`n" | Select-Object -First 1
        Add-XrResult -Area 'Quest 3' -Check 'ADB' -Status 'PASS' -Detail "$ver ($adb)"
        $devs = @(Get-XrAdbDevices)
        foreach ($d in $devs) {
            Add-XrResult -Area 'Quest 3' -Check 'adb devices -l' -Status 'INFO' -Detail ("{0} state={1} model={2} product={3}" -f (Hide-XrSerial $d.Serial), $d.State, $d.Model, $d.Product)
        }
        $q = Find-XrQuestDevice -Serial $cfg.metaquest3.adbSerial
        if (-not $q) {
            Add-XrResult -Area 'Quest 3' -Check 'USB-Verbindung' -Status 'BLOCKED' -Detail 'No Quest found via adb. Connect USB-C, enable developer mode in the Meta Horizon app, allow USB debugging in the headset.'
        }
        elseif ($q.State -eq 'unauthorized') {
            Add-XrResult -Area 'Quest 3' -Check 'USB-Debugging' -Status 'BLOCKED' -Detail 'Device unauthorized - put on the headset and accept "Allow USB debugging".'
        }
        elseif ($q.State -ne 'device') {
            Add-XrResult -Area 'Quest 3' -Check 'USB-Verbindung' -Status 'FAIL' -Detail "state=$($q.State)"
        }
        else {
            Add-XrResult -Area 'Quest 3' -Check 'USB-Verbindung + Entwicklermodus' -Status 'PASS' -Detail ("model={0}" -f $q.Model)
            $props = Get-XrAndroidProps -Serial $q.Serial
            foreach ($k in $props.Keys) { Add-XrResult -Area 'Quest 3' -Check $k -Status 'INFO' -Detail ([string]$props[$k]) }
            $facts.questProps = $props
            if ($props['ro.product.cpu.abilist'] -match 'arm64-v8a' -or $props['ro.product.cpu.abi'] -eq 'arm64-v8a') { Add-XrResult -Area 'Quest 3' -Check 'ARM64-v8a' -Status 'PASS' -Detail $props['ro.product.cpu.abilist'] }
            else { Add-XrResult -Area 'Quest 3' -Check 'ARM64-v8a' -Status 'FAIL' -Detail ([string]$props['ro.product.cpu.abilist']) }

            $wa = @(Find-XrAndroidPackages -Serial $q.Serial -Pattern '(?i)whatsapp')
            if ($wa.Count -gt 0) { Add-XrResult -Area 'Quest 3' -Check 'Offizielle WhatsApp-App installiert' -Status 'PASS' -Detail ($wa -join ', '); $facts.questWhatsAppPackages = $wa }
            else { Add-XrResult -Area 'Quest 3' -Check 'Offizielle WhatsApp-App installiert' -Status 'FAIL' -Detail 'not installed - install from Meta Horizon Store (see INSTALLATION.md)' }
            $br = @(Find-XrAndroidPackages -Serial $q.Serial -Pattern '(?i)browser')
            Add-XrResult -Area 'Quest 3' -Check 'Browser-Pakete' -Status 'INFO' -Detail ($br -join ', ')

            $intentChecks = @(
                @{ Name = 'SEND text/plain'; Action = 'android.intent.action.SEND'; Mime = 'text/plain' },
                @{ Name = 'SEND image/*'; Action = 'android.intent.action.SEND'; Mime = 'image/jpeg' },
                @{ Name = 'SEND application/pdf'; Action = 'android.intent.action.SEND'; Mime = 'application/pdf' },
                @{ Name = 'VIEW https://wa.me/'; Action = 'android.intent.action.VIEW'; Data = 'https://wa.me/' },
                @{ Name = 'VIEW whatsapp://send'; Action = 'android.intent.action.VIEW'; Data = 'whatsapp://send?text=test' }
            )
            foreach ($ic in $intentChecks) {
                $data = $null; $mime = $null
                if ($ic.ContainsKey('Data')) { $data = $ic.Data }
                if ($ic.ContainsKey('Mime')) { $mime = $ic.Mime }
                $handlers = @(Get-XrIntentHandlers -Serial $q.Serial -Action $ic.Action -Data $data -MimeType $mime)
                $waH = @($handlers | Where-Object { $_ -match '(?i)whatsapp' })
                if ($waH.Count -gt 0) { Add-XrResult -Area 'Quest 3' -Check "Intent $($ic.Name) -> WhatsApp" -Status 'PASS' -Detail ($waH -join ', ') }
                else { Add-XrResult -Area 'Quest 3' -Check "Intent $($ic.Name) -> WhatsApp" -Status 'INFO' -Detail ("no WhatsApp handler; handlers: {0}" -f ($handlers -join ', ')) }
            }
        }
    }
}

$rep = Export-XrReport -Name 'diagnostics' -Facts $facts
Write-Host ''
Write-Host "Markdown report: $($rep.Markdown)" -ForegroundColor Cyan
Write-Host 'Copy the relevant rows into docs\COMPATIBILITY.md / docs\TEST_REPORT.md (no personal data is contained).' -ForegroundColor Cyan
