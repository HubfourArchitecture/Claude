#requires -Version 5.1
<#
  WhatsApp XR - common helpers: paths, configuration, logging with redaction,
  result collection and report export.

  Privacy rules enforced here (see docs/SECURITY.md):
  - Every log line passes Protect-XrText (masks phone-number-like digit runs,
    credentials in key=value form, Authorization headers, CSRF tokens).
  - Nothing in this module ever reads WhatsApp data.
  ASCII only: Windows PowerShell 5.1 reads BOM-less files as ANSI.
#>

Set-StrictMode -Version 2.0

$script:XrLogFile = $null
$script:XrResults = New-Object System.Collections.ArrayList

function Get-XrRoot {
    [CmdletBinding()] param()
    # src/shared/powershell -> repository root
    return (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
}

function Protect-XrText {
    [CmdletBinding()]
    param([Parameter(ValueFromPipeline = $true)][AllowNull()][AllowEmptyString()][string]$Text)
    process {
        if ([string]::IsNullOrEmpty($Text)) { return $Text }
        $t = $Text
        # key=value / key: value secrets
        $t = [regex]::Replace($t, '(?i)\b(password|passwd|pwd|secret|token|apikey|api_key|csrf-token|x-csrf-token|session|cookie)\b(\s*[:=]\s*)("[^"]*"|[^\s;,&]+)', '$1$2<redacted>')
        # HTTP auth headers
        $t = [regex]::Replace($t, '(?i)\b(authorization\s*:\s*)(basic|bearer|digest)\s+\S+', '$1$2 <redacted>')
        # WhatsApp JIDs (number@s.whatsapp.net, id@g.us)
        $t = [regex]::Replace($t, '(?i)[\w.\-]+@(s\.whatsapp\.net|g\.us|c\.us)', '<redacted-jid>')
        # Phone-number-like sequences: +43 664 1234567, 0043..., 06641234567
        $t = [regex]::Replace($t, '\+\d[\d \-/]{6,}\d', '<redacted-phone>')
        $t = [regex]::Replace($t, '(?<![\w.])\d{9,}(?![\w.])', '<redacted-digits>')
        return $t
    }
}

function Hide-XrSerial {
    [CmdletBinding()] param([AllowNull()][AllowEmptyString()][string]$Serial)
    if ([string]::IsNullOrEmpty($Serial)) { return $Serial }
    if ($Serial.Length -le 4) { return '****' }
    return $Serial.Substring(0, 4) + ('*' * ($Serial.Length - 4))
}

function Initialize-XrLog {
    [CmdletBinding()] param([Parameter(Mandatory = $true)][string]$Name)
    $logDir = Join-Path (Get-XrRoot) 'logs'
    if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir | Out-Null }
    $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
    $script:XrLogFile = Join-Path $logDir ("{0}_{1}.log" -f $Name, $stamp)
    $script:XrResults = New-Object System.Collections.ArrayList
    Write-XrLog -Level INFO -Message ("Log started: {0} (PowerShell {1} {2})" -f $Name, $PSVersionTable.PSVersion, $PSVersionTable.PSEdition)
    return $script:XrLogFile
}

function Write-XrLog {
    [CmdletBinding()]
    param(
        [ValidateSet('DEBUG', 'INFO', 'WARN', 'ERROR', 'OK')][string]$Level = 'INFO',
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Message
    )
    $safe = Protect-XrText $Message
    $line = "{0} [{1}] {2}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $safe
    if ($script:XrLogFile) { Add-Content -Path $script:XrLogFile -Value $line -Encoding UTF8 }
    $color = switch ($Level) { 'ERROR' { 'Red' } 'WARN' { 'Yellow' } 'OK' { 'Green' } 'DEBUG' { 'DarkGray' } default { 'Gray' } }
    if ($Level -ne 'DEBUG' -or $VerbosePreference -ne 'SilentlyContinue') {
        Write-Host $line -ForegroundColor $color
    }
}

function Add-XrResult {
    <#
      Status values follow the test matrix of the task:
      PASS, FAIL, BLOCKED, NOT TESTED, UNSUPPORTED - plus INFO for pure facts.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Area,
        [Parameter(Mandatory = $true)][string]$Check,
        [Parameter(Mandatory = $true)][ValidateSet('PASS', 'FAIL', 'BLOCKED', 'NOT TESTED', 'UNSUPPORTED', 'INFO', 'WARN')][string]$Status,
        [AllowEmptyString()][string]$Detail = ''
    )
    $obj = [pscustomobject]@{
        Area   = $Area
        Check  = $Check
        Status = $Status
        Detail = (Protect-XrText $Detail)
    }
    [void]$script:XrResults.Add($obj)
    $lvl = switch ($Status) { 'PASS' { 'OK' } 'FAIL' { 'ERROR' } 'BLOCKED' { 'WARN' } 'WARN' { 'WARN' } default { 'INFO' } }
    Write-XrLog -Level $lvl -Message ("[{0}] {1}: {2} {3}" -f $Area, $Check, $Status, $Detail)
}

function Get-XrResults { [CmdletBinding()] param() return $script:XrResults.ToArray() }

function ConvertTo-XrMarkdownTable {
    [CmdletBinding()] param([Parameter(Mandatory = $true)][AllowEmptyCollection()][object[]]$Results)
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine('| Bereich | Pruefung | Status | Detail |')
    [void]$sb.AppendLine('|---|---|---|---|')
    foreach ($r in $Results) {
        $d = ([string]$r.Detail) -replace '\|', '/' -replace "`r?`n", ' '
        [void]$sb.AppendLine(("| {0} | {1} | {2} | {3} |" -f $r.Area, $r.Check, $r.Status, $d))
    }
    return $sb.ToString()
}

function Export-XrReport {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Name, [hashtable]$Facts = @{})
    $logDir = Join-Path (Get-XrRoot) 'logs'
    if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir | Out-Null }
    $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
    $results = @(Get-XrResults)
    $jsonPath = Join-Path $logDir ("{0}_{1}.json" -f $Name, $stamp)
    $mdPath = Join-Path $logDir ("{0}_{1}.md" -f $Name, $stamp)
    $payload = [ordered]@{
        generated = (Get-Date).ToString('o')
        computer  = 'redacted'
        facts     = $Facts
        results   = $results
    }
    ($payload | ConvertTo-Json -Depth 8) | ForEach-Object { Protect-XrText $_ } | Set-Content -Path $jsonPath -Encoding UTF8
    $md = "# $Name - $stamp`r`n`r`n" + (ConvertTo-XrMarkdownTable -Results $results)
    Set-Content -Path $mdPath -Value $md -Encoding UTF8
    Write-XrLog -Level OK -Message "Report written: $mdPath"
    return [pscustomobject]@{ Json = $jsonPath; Markdown = $mdPath }
}

function Get-XrConfig {
    [CmdletBinding()] param()
    $root = Get-XrRoot
    $example = Join-Path $root 'config\whatsapp_xr.example.json'
    $local = Join-Path $root 'config\whatsapp_xr.local.json'
    $path = $example
    if (Test-Path $local) { $path = $local }
    return (Get-Content -Path $path -Raw | ConvertFrom-Json)
}

function Save-XrLocalConfigValue {
    <# Sets a value in config/whatsapp_xr.local.json (created from the example on first use). #>
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Section, [Parameter(Mandatory = $true)][string]$Key, [AllowEmptyString()][string]$Value)
    $root = Get-XrRoot
    $local = Join-Path $root 'config\whatsapp_xr.local.json'
    if (-not (Test-Path $local)) { Copy-Item (Join-Path $root 'config\whatsapp_xr.example.json') $local }
    $cfg = Get-Content -Path $local -Raw | ConvertFrom-Json
    $cfg.$Section | Add-Member -NotePropertyName $Key -NotePropertyValue $Value -Force
    ($cfg | ConvertTo-Json -Depth 6) | Set-Content -Path $local -Encoding UTF8
}

function Test-XrCommand {
    [CmdletBinding()] param([Parameter(Mandatory = $true)][string]$Name)
    return [bool](Get-Command $Name -ErrorAction SilentlyContinue)
}

function Test-XrWindows {
    [CmdletBinding()] param()
    if ($PSVersionTable.PSEdition -eq 'Desktop') { return $true }
    return [bool]$IsWindows
}

function Confirm-XrAction {
    <# Explicit yes/no prompt for anything that changes the system. -Yes skips (for documented automation). #>
    [CmdletBinding()] param([Parameter(Mandatory = $true)][string]$Question, [switch]$Yes)
    if ($Yes) { return $true }
    $a = Read-Host ("{0} [j/N]" -f $Question)
    return ($a -match '^(j|ja|y|yes)$')
}

Export-ModuleMember -Function Get-XrRoot, Protect-XrText, Hide-XrSerial, Initialize-XrLog, Write-XrLog, Add-XrResult, Get-XrResults, ConvertTo-XrMarkdownTable, Export-XrReport, Get-XrConfig, Save-XrLocalConfigValue, Test-XrCommand, Test-XrWindows, Confirm-XrAction
