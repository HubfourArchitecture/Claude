#requires -Version 5.1
<# Dot-sourced helper: opens a pinned Device Portal session using config\whatsapp_xr.local.json. #>

function Open-XrHoloLensSession {
    [CmdletBinding()]
    param([string]$Address, [pscredential]$Credential, [switch]$NonInteractive)
    $cfg = Get-XrConfig
    if (-not $Address -and $cfg.hololens2.deviceAddress) { $Address = $cfg.hololens2.deviceAddress }
    $target = $null
    foreach ($u in @(Get-XrHoloLensCandidateUris -Address $Address)) {
        if ($u -notlike 'https://*') { continue }
        $p = Test-XrWdpEndpoint -BaseUri $u
        if ($p.Reachable) { $target = $u; break }
    }
    if (-not $target -and [bool]$cfg.hololens2.allowLegacyIpOverUsbProbe) {
        $p = Test-XrWdpEndpoint -BaseUri 'https://127.0.0.1:10443'
        if ($p.Reachable) { $target = 'https://127.0.0.1:10443' }
    }
    if (-not $target) { return $null }
    if (-not $Credential) {
        if ($NonInteractive) { throw 'Device Portal credentials required (-Credential).' }
        $Credential = Get-Credential -Message "Device Portal user/password for $target (memory only)"
    }
    $s = Connect-XrWdp -BaseUri $target -Credential $Credential -PinnedSha256 $cfg.hololens2.pinnedCertSha256 -Interactive:(-not $NonInteractive)
    if ($s.PinnedSha256 -ne $cfg.hololens2.pinnedCertSha256) {
        Save-XrLocalConfigValue -Section 'hololens2' -Key 'pinnedCertSha256' -Value $s.PinnedSha256
        Save-XrLocalConfigValue -Section 'hololens2' -Key 'deviceAddress' -Value $target
    }
    return $s
}
