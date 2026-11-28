#requires -Version 5.1
<#
  WhatsApp XR - minimal Windows Device Portal (WDP) client for HoloLens 2.

  Security model (docs/SECURITY.md):
  - TLS certificate validation is NEVER disabled. HoloLens uses a self-signed
    device certificate, so we use trust-on-first-use pinning: the SHA-256 of
    the device certificate is shown once, the user confirms it, and from then
    on only exactly that certificate is accepted.
  - Credentials come from Get-Credential at runtime and are kept in memory only.
  - Authenticated calls are only made over HTTPS.

  Protocol notes (verify against the device, see docs/COMPATIBILITY.md):
  - Endpoints: learn.microsoft.com device-portal-api-core / device-portal-api-reference.
  - "hex64" in Microsoft docs = Base64 of the UTF-8 string (as in Microsoft's
    WindowsDevicePortalWrapper). Encoding is configurable via -Encoding.
  - User name prefix "auto-" and the CSRF-Token cookie / X-CSRF-Token header
    follow WindowsDevicePortalWrapper; plain user name is tried as fallback.
#>

Set-StrictMode -Version 2.0

if ($PSVersionTable.PSEdition -eq 'Desktop') {
    Add-Type -AssemblyName System.Net.Http
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
}

if (-not ('WhatsAppXR.XrPinnedClient' -as [type])) {
    $source = @'
using System;
using System.Net;
using System.Net.Http;
using System.Net.Security;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Threading.Tasks;

namespace WhatsAppXR
{
    public class XrHttpResult
    {
        public int StatusCode;
        public string Body;
        public string Error;
        public string ErrorKind;
        public string ContentType;
    }

    public class XrPinnedClient : IDisposable
    {
        public string PinnedSha256;
        public string LastSeenSha256;
        public string LastSeenSubject;
        public bool LastSeenChainValid;
        public bool LastValidationRejected;
        public Uri BaseUri;
        private readonly HttpClientHandler handler;
        private readonly HttpClient client;

        public XrPinnedClient(string baseUri, string pinnedSha256, string user, string password, int timeoutSeconds)
        {
            BaseUri = new Uri(baseUri);
            PinnedSha256 = NormalizeThumbprint(pinnedSha256);
            handler = new HttpClientHandler();
            handler.UseCookies = true;
            handler.CookieContainer = new CookieContainer();
            handler.AllowAutoRedirect = false;
            handler.ServerCertificateCustomValidationCallback = Validate;
            if (!string.IsNullOrEmpty(user))
            {
                handler.Credentials = new NetworkCredential(user, password);
            }
            client = new HttpClient(handler);
            client.Timeout = TimeSpan.FromSeconds(timeoutSeconds);
        }

        public static string NormalizeThumbprint(string tp)
        {
            if (string.IsNullOrWhiteSpace(tp)) return null;
            return tp.Replace(":", "").Replace(" ", "").Trim().ToUpperInvariant();
        }

        public static string Sha256Hex(byte[] data)
        {
            using (SHA256 s = SHA256.Create())
            {
                return BitConverter.ToString(s.ComputeHash(data)).Replace("-", "");
            }
        }

        private bool Validate(HttpRequestMessage msg, X509Certificate2 cert, X509Chain chain, SslPolicyErrors errors)
        {
            LastValidationRejected = false;
            if (cert == null) { LastValidationRejected = true; return false; }
            LastSeenSha256 = Sha256Hex(cert.RawData);
            LastSeenSubject = cert.Subject;
            LastSeenChainValid = (errors == SslPolicyErrors.None);
            bool ok;
            if (PinnedSha256 != null)
            {
                ok = string.Equals(LastSeenSha256, PinnedSha256, StringComparison.OrdinalIgnoreCase);
            }
            else
            {
                ok = (errors == SslPolicyErrors.None);
            }
            LastValidationRejected = !ok;
            return ok;
        }

        public string GetCsrfToken()
        {
            foreach (Cookie c in handler.CookieContainer.GetCookies(BaseUri))
            {
                if (c.Name == "CSRF-Token") return c.Value;
            }
            return null;
        }

        public XrHttpResult Send(string method, string pathAndQuery, HttpContent content)
        {
            XrHttpResult r = new XrHttpResult();
            try
            {
                HttpRequestMessage req = new HttpRequestMessage(new HttpMethod(method), new Uri(BaseUri, pathAndQuery));
                if (!string.Equals(method, "GET", StringComparison.OrdinalIgnoreCase))
                {
                    string token = GetCsrfToken();
                    if (token != null) req.Headers.TryAddWithoutValidation("X-CSRF-Token", token);
                }
                if (content != null) req.Content = content;
                using (HttpResponseMessage resp = client.SendAsync(req).GetAwaiter().GetResult())
                {
                    r.StatusCode = (int)resp.StatusCode;
                    if (resp.Content != null)
                    {
                        r.Body = resp.Content.ReadAsStringAsync().GetAwaiter().GetResult();
                        if (resp.Content.Headers.ContentType != null) r.ContentType = resp.Content.Headers.ContentType.MediaType;
                    }
                }
            }
            catch (Exception ex)
            {
                string kind = "Network";
                Exception e = ex;
                while (e != null)
                {
                    if (e is System.Security.Authentication.AuthenticationException) kind = "Tls";
                    if (e is TaskCanceledException) kind = "Timeout";
                    e = e.InnerException;
                }
                if (LastValidationRejected) kind = "Tls";
                r.StatusCode = 0;
                r.ErrorKind = kind;
                r.Error = ex.GetBaseException().Message;
            }
            return r;
        }

        public void Dispose()
        {
            client.Dispose();
        }
    }
}
'@
    if ($PSVersionTable.PSEdition -eq 'Desktop') {
        Add-Type -TypeDefinition $source -Language CSharp -ReferencedAssemblies @([System.Net.Http.HttpClient].Assembly.Location, 'System.dll')
    }
    else {
        Add-Type -TypeDefinition $source -Language CSharp
    }
}

function ConvertTo-XrWdpParam {
    <# Encodes a value the way WDP expects for "hex64" parameters (Base64 of UTF-8). #>
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Value, [ValidateSet('Base64', 'Hex')][string]$Encoding = 'Base64')
    $bytes = [Text.Encoding]::UTF8.GetBytes($Value)
    if ($Encoding -eq 'Hex') { return (($bytes | ForEach-Object { $_.ToString('x2') }) -join '') }
    return [Convert]::ToBase64String($bytes)
}

function New-XrWdpQuery {
    [CmdletBinding()] param([hashtable]$Query)
    if (-not $Query -or $Query.Count -eq 0) { return '' }
    $parts = foreach ($k in ($Query.Keys | Sort-Object)) {
        '{0}={1}' -f [Uri]::EscapeDataString([string]$k), [Uri]::EscapeDataString([string]$Query[$k])
    }
    return '?' + ($parts -join '&')
}

function Test-XrWdpEndpoint {
    <#
      Unauthenticated reachability probe. Sends no credentials.
      For HTTPS it records the presented certificate (SHA-256) without trusting it.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$BaseUri, [int]$TimeoutSeconds = 4)
    $c = New-Object WhatsAppXR.XrPinnedClient($BaseUri, $null, $null, $null, $TimeoutSeconds)
    try {
        $r = $c.Send('GET', '/api/os/info', $null)
        $reachable = ($r.StatusCode -gt 0) -or ($r.ErrorKind -eq 'Tls' -and $c.LastSeenSha256)
        return [pscustomobject]@{
            BaseUri         = $BaseUri
            Reachable       = [bool]$reachable
            StatusCode      = $r.StatusCode
            ErrorKind       = $r.ErrorKind
            Error           = $r.Error
            CertSha256      = $c.LastSeenSha256
            CertSubject     = $c.LastSeenSubject
            CertChainValid  = $c.LastSeenChainValid
        }
    }
    finally { $c.Dispose() }
}

function Connect-XrWdp {
    <#
      Opens an authenticated, certificate-pinned WDP session.
      -PinnedSha256: previously confirmed certificate hash. If empty and -Interactive,
      the user is shown the certificate and asked to confirm it (TOFU).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$BaseUri,
        [Parameter(Mandatory = $true)][pscredential]$Credential,
        [string]$PinnedSha256,
        [switch]$Interactive,
        [int]$TimeoutSeconds = 15
    )
    if ($BaseUri -notmatch '^https://') { throw "Authenticated WDP calls require HTTPS. Refusing to send credentials to $BaseUri" }

    $pin = [WhatsAppXR.XrPinnedClient]::NormalizeThumbprint($PinnedSha256)
    if (-not $pin) {
        $probe = Test-XrWdpEndpoint -BaseUri $BaseUri
        if (-not $probe.CertSha256) { throw "No TLS certificate received from $BaseUri ($($probe.ErrorKind): $($probe.Error))" }
        if ($probe.CertChainValid) {
            $pin = $probe.CertSha256
        }
        elseif ($Interactive) {
            Write-Host ''
            Write-Host 'HoloLens Device Portal presents a self-signed certificate:' -ForegroundColor Yellow
            Write-Host ("  Subject : {0}" -f $probe.CertSubject)
            Write-Host ("  SHA-256 : {0}" -f $probe.CertSha256)
            Write-Host 'Compare it with the certificate shown on the device portal page (https://<device>/devicepair.htm or System > Preferences > Device security).'
            $a = Read-Host 'Trust exactly this certificate for this device? [j/N]'
            if ($a -notmatch '^(j|ja|y|yes)$') { throw 'Certificate not confirmed by user.' }
            $pin = $probe.CertSha256
        }
        else {
            throw ("Untrusted certificate SHA-256 {0}. Re-run interactively or pass -PinnedSha256 after verifying it." -f $probe.CertSha256)
        }
    }

    $user = $Credential.UserName
    $pass = $Credential.GetNetworkCredential().Password
    $candidates = @()
    if ($user -notlike 'auto-*') { $candidates += ('auto-' + $user) }
    $candidates += $user

    $last = $null
    foreach ($u in $candidates) {
        $client = New-Object WhatsAppXR.XrPinnedClient($BaseUri, $pin, $u, $pass, $TimeoutSeconds)
        $r = $client.Send('GET', '/api/os/info', $null)
        if ($r.StatusCode -eq 200) {
            return [pscustomobject]@{
                PSTypeName = 'WhatsAppXR.WdpSession'
                BaseUri    = $BaseUri
                Client     = $client
                PinnedSha256 = $pin
                OsInfo     = ($r.Body | ConvertFrom-Json)
            }
        }
        $last = $r
        $client.Dispose()
        if ($r.StatusCode -ne 401) { break }
    }
    if ($last.StatusCode -eq 401) { throw 'Device Portal rejected the credentials (401).' }
    throw ("Device Portal connection failed: HTTP {0} {1} {2}" -f $last.StatusCode, $last.ErrorKind, $last.Error)
}

function Invoke-XrWdp {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]$Session,
        [ValidateSet('GET', 'POST', 'DELETE', 'PUT')][string]$Method = 'GET',
        [Parameter(Mandatory = $true)][string]$Path,
        [hashtable]$Query,
        $Content = $null,
        [switch]$Raw
    )
    $r = $Session.Client.Send($Method, ($Path + (New-XrWdpQuery -Query $Query)), $Content)
    if ($Raw) { return $r }
    if ($r.StatusCode -lt 200 -or $r.StatusCode -ge 300) {
        throw ("WDP {0} {1} failed: HTTP {2} {3}" -f $Method, $Path, $r.StatusCode, $r.Error)
    }
    if ($r.Body -and $r.ContentType -match 'json') { return ($r.Body | ConvertFrom-Json) }
    return $r.Body
}

function Get-XrWdpPackages {
    [CmdletBinding()] param([Parameter(Mandatory = $true)]$Session)
    $res = Invoke-XrWdp -Session $Session -Path '/api/app/packagemanager/packages'
    if ($res -is [string]) { $res = $res | ConvertFrom-Json }
    return @($res.InstalledPackages)
}

function Find-XrWdpPackage {
    [CmdletBinding()] param([Parameter(Mandatory = $true)]$Session, [Parameter(Mandatory = $true)][string]$Like)
    return @(Get-XrWdpPackages -Session $Session | Where-Object { $_.Name -like $Like -or $_.PackageFullName -like $Like })
}

function Format-XrPackageVersion {
    [CmdletBinding()] param($Version)
    if (-not $Version) { return '' }
    return ('{0}.{1}.{2}.{3}' -f $Version.Major, $Version.Minor, $Version.Build, $Version.Revision)
}

function Start-XrWdpApp {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Session, [Parameter(Mandatory = $true)]$Package, [ValidateSet('Base64', 'Hex')][string]$Encoding = 'Base64')
    $q = @{
        appid   = (ConvertTo-XrWdpParam -Value $Package.PackageRelativeId -Encoding $Encoding)
        package = (ConvertTo-XrWdpParam -Value $Package.PackageFullName -Encoding $Encoding)
    }
    $r = Invoke-XrWdp -Session $Session -Method POST -Path '/api/taskmanager/app' -Query $q -Raw
    return $r
}

function Install-XrWdpPackage {
    <# Uploads an .appx/.msix(bundle) plus dependencies and waits for completion. #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]$Session,
        [Parameter(Mandatory = $true)][string]$PackagePath,
        [string[]]$DependencyPaths = @(),
        [int]$TimeoutSeconds = 600
    )
    $files = @($PackagePath) + @($DependencyPaths)
    $multipart = New-Object System.Net.Http.MultipartFormDataContent
    $streams = @()
    try {
        foreach ($f in $files) {
            $name = [IO.Path]::GetFileName($f)
            $fs = [IO.File]::OpenRead($f)
            $streams += $fs
            $sc = New-Object System.Net.Http.StreamContent($fs)
            $sc.Headers.ContentType = New-Object System.Net.Http.Headers.MediaTypeHeaderValue('application/octet-stream')
            $multipart.Add($sc, $name, $name)
        }
        $q = @{ package = [IO.Path]::GetFileName($PackagePath) }
        $r = Invoke-XrWdp -Session $Session -Method POST -Path '/api/app/packagemanager/package' -Query $q -Content $multipart -Raw
        if ($r.StatusCode -lt 200 -or $r.StatusCode -ge 300) {
            throw ("Upload failed: HTTP {0} {1} {2}" -f $r.StatusCode, $r.Error, $r.Body)
        }
    }
    finally {
        foreach ($s in $streams) { $s.Dispose() }
        $multipart.Dispose()
    }
    return (Wait-XrWdpInstall -Session $Session -TimeoutSeconds $TimeoutSeconds)
}

function Wait-XrWdpInstall {
    [CmdletBinding()] param([Parameter(Mandatory = $true)]$Session, [int]$TimeoutSeconds = 600, [int]$PollSeconds = 2)
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $deadline) {
        $r = Invoke-XrWdp -Session $Session -Path '/api/app/packagemanager/state' -Raw
        if ($r.StatusCode -eq 204) { Start-Sleep -Seconds $PollSeconds; continue }
        $state = $null
        if ($r.Body) { try { $state = $r.Body | ConvertFrom-Json } catch { $state = $null } }
        $success = $false
        if ($state -and ($state.PSObject.Properties.Name -contains 'Success')) { $success = [bool]$state.Success }
        elseif ($r.StatusCode -eq 200 -and -not $state) { $success = $true }
        return [pscustomobject]@{ Success = $success; StatusCode = $r.StatusCode; State = $state; Body = $r.Body }
    }
    return [pscustomobject]@{ Success = $false; StatusCode = 0; State = $null; Body = 'Timeout waiting for install state' }
}

function Remove-XrWdpPackage {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param([Parameter(Mandatory = $true)]$Session, [Parameter(Mandatory = $true)][string]$PackageFullName)
    if ($PSCmdlet.ShouldProcess($PackageFullName, 'Uninstall from HoloLens')) {
        return (Invoke-XrWdp -Session $Session -Method DELETE -Path '/api/app/packagemanager/package' -Query @{ package = $PackageFullName } -Raw)
    }
}

function Get-XrWdpCrashDumps {
    [CmdletBinding()] param([Parameter(Mandatory = $true)]$Session)
    $r = Invoke-XrWdp -Session $Session -Path '/api/debug/dump/usermode/dumps' -Raw
    if ($r.StatusCode -ne 200 -or -not $r.Body) { return @() }
    try { return @(($r.Body | ConvertFrom-Json).CrashDumps) } catch { return @() }
}

function Get-XrHoloLensCandidateUris {
    <#
      Builds the list of Device Portal base URIs to probe:
      1. explicit address (config / parameter)
      2. UsbNcm link-local neighbours on the PC (169.254.x.x) - recommended USB path
      3. Legacy IpOverUsb endpoints 127.0.0.1:10443 (https) and :10080 (http)
    #>
    [CmdletBinding()] param([string]$Address, [switch]$IncludeLegacy)
    $list = New-Object System.Collections.ArrayList
    if ($Address) {
        if ($Address -match '^https?://') { [void]$list.Add($Address.TrimEnd('/')) } else { [void]$list.Add("https://$Address") }
    }
    if (Get-Command Get-NetIPAddress -ErrorAction SilentlyContinue) {
        $ll = @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -like '169.254.*' })
        foreach ($a in $ll) {
            $nb = @(Get-NetNeighbor -InterfaceIndex $a.InterfaceIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue |
                    Where-Object { $_.IPAddress -like '169.254.*' -and $_.IPAddress -ne '169.254.255.255' -and $_.State -ne 'Unreachable' -and $_.State -ne 'Permanent' })
            foreach ($n in $nb) { [void]$list.Add("https://$($n.IPAddress)") }
        }
    }
    if ($IncludeLegacy) {
        [void]$list.Add('https://127.0.0.1:10443')
        [void]$list.Add('http://127.0.0.1:10080')
    }
    return @($list | Select-Object -Unique)
}

Export-ModuleMember -Function ConvertTo-XrWdpParam, New-XrWdpQuery, Test-XrWdpEndpoint, Connect-XrWdp, Invoke-XrWdp, Get-XrWdpPackages, Find-XrWdpPackage, Format-XrPackageVersion, Start-XrWdpApp, Install-XrWdpPackage, Wait-XrWdpInstall, Remove-XrWdpPackage, Get-XrWdpCrashDumps, Get-XrHoloLensCandidateUris
