#requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\..\src\shared\powershell\WhatsAppXR.Wdp.psm1') -Force
}

Describe 'WDP parameter encoding' {
    It 'Base64-encodes UTF-8 like WindowsDevicePortalWrapper Hex64Encode' {
        ConvertTo-XrWdpParam -Value 'Microsoft.MicrosoftEdge.Stable_8wekyb3d8bbwe!App' | Should -Be 'TWljcm9zb2Z0Lk1pY3Jvc29mdEVkZ2UuU3RhYmxlXzh3ZWt5YjNkOGJid2UhQXBw'
    }
    It 'supports hex as alternative' {
        ConvertTo-XrWdpParam -Value 'AB' -Encoding Hex | Should -Be '4142'
    }
    It 'builds sorted, escaped query strings' {
        New-XrWdpQuery -Query @{ package = 'a+b=c'; appid = 'x y' } | Should -Be '?appid=x%20y&package=a%2Bb%3Dc'
        New-XrWdpQuery -Query @{} | Should -Be ''
    }
    It 'normalises thumbprints' {
        [WhatsAppXR.XrPinnedClient]::NormalizeThumbprint('ab:cd ef') | Should -Be 'ABCDEF'
        [WhatsAppXR.XrPinnedClient]::NormalizeThumbprint('') | Should -BeNullOrEmpty
    }
    It 'refuses to send credentials over plain HTTP' {
        $c = New-Object pscredential('u', (ConvertTo-SecureString 'p' -AsPlainText -Force))
        { Connect-XrWdp -BaseUri 'http://127.0.0.1:10080' -Credential $c } | Should -Throw '*require HTTPS*'
    }
}

Describe 'WDP client against local HTTPS mock' -Tag 'Integration' {
    BeforeAll {
        $script:skip = $true
        $node = Get-Command node -ErrorAction SilentlyContinue
        $isWin = ($PSVersionTable.PSEdition -eq 'Desktop') -or $IsWindows
        if ($node -and $isWin -and (Get-Command New-SelfSignedCertificate -ErrorAction SilentlyContinue)) {
            $script:skip = $false
            $script:pfxPass = 'mock-' + [guid]::NewGuid().ToString('N').Substring(0, 12)
            $script:cert = New-SelfSignedCertificate -DnsName 'localhost', '127.0.0.1' -CertStoreLocation 'Cert:\CurrentUser\My' -NotAfter (Get-Date).AddDays(1) -FriendlyName 'WhatsAppXR WDP mock (test)'
            $script:pfx = Join-Path ([IO.Path]::GetTempPath()) ("wdpmock_{0}.pfx" -f [guid]::NewGuid().ToString('N'))
            $null = Export-PfxCertificate -Cert $script:cert -FilePath $script:pfx -Password (ConvertTo-SecureString $script:pfxPass -AsPlainText -Force)
            $script:expectedSha = ([System.Security.Cryptography.SHA256]::Create().ComputeHash($script:cert.RawData) | ForEach-Object { $_.ToString('X2') }) -join ''
            $script:port = Get-Random -Minimum 20000 -Maximum 40000
            $mock = Join-Path $PSScriptRoot '..\mocks\wdp_mock.mjs'
            $script:proc = Start-Process -FilePath $node.Source -ArgumentList @("`"$mock`"", "`"$($script:pfx)`"", $script:pfxPass, $script:port, 'tester', 'secret1234') -PassThru -WindowStyle Hidden -RedirectStandardOutput (Join-Path ([IO.Path]::GetTempPath()) 'wdpmock.out')
            $deadline = (Get-Date).AddSeconds(20)
            do { Start-Sleep -Milliseconds 300; $ready = (Test-NetConnection 127.0.0.1 -Port $script:port -InformationLevel Quiet -WarningAction SilentlyContinue) } until ($ready -or (Get-Date) -gt $deadline)
            $script:base = "https://127.0.0.1:$($script:port)"
            $script:cred = New-Object pscredential('tester', (ConvertTo-SecureString 'secret1234' -AsPlainText -Force))
        }
    }
    AfterAll {
        if ($script:proc) { Stop-Process -Id $script:proc.Id -Force -ErrorAction SilentlyContinue }
        if ($script:cert) { Remove-Item -Path ("Cert:\CurrentUser\My\" + $script:cert.Thumbprint) -ErrorAction SilentlyContinue }
        if ($script:pfx) { Remove-Item $script:pfx -ErrorAction SilentlyContinue }
    }

    It 'probe reports the untrusted certificate without trusting it' {
        if ($script:skip) { Set-ItResult -Skipped -Because 'needs Windows + node'; return }
        $p = Test-XrWdpEndpoint -BaseUri $script:base
        $p.Reachable | Should -BeTrue
        $p.CertSha256 | Should -Be $script:expectedSha
        $p.CertChainValid | Should -BeFalse
        $p.StatusCode | Should -Be 0
    }
    It 'refuses an unconfirmed self-signed certificate in non-interactive mode' {
        if ($script:skip) { Set-ItResult -Skipped -Because 'needs Windows + node'; return }
        { Connect-XrWdp -BaseUri $script:base -Credential $script:cred } | Should -Throw "*$($script:expectedSha)*"
    }
    It 'refuses a wrong pin' {
        if ($script:skip) { Set-ItResult -Skipped -Because 'needs Windows + node'; return }
        { Connect-XrWdp -BaseUri $script:base -Credential $script:cred -PinnedSha256 ('00' * 32) } | Should -Throw
    }
    It 'rejects wrong credentials' {
        if ($script:skip) { Set-ItResult -Skipped -Because 'needs Windows + node'; return }
        $bad = New-Object pscredential('tester', (ConvertTo-SecureString 'wrongpass' -AsPlainText -Force))
        { Connect-XrWdp -BaseUri $script:base -Credential $bad -PinnedSha256 $script:expectedSha } | Should -Throw '*401*'
    }
    It 'connects with the pinned certificate and auto- user prefix, installs, launches and uninstalls' {
        if ($script:skip) { Set-ItResult -Skipped -Because 'needs Windows + node'; return }
        $s = Connect-XrWdp -BaseUri $script:base -Credential $script:cred -PinnedSha256 $script:expectedSha
        try {
            $s.OsInfo.ComputerName | Should -Be 'HOLOLENS-MOCK'
            (Invoke-XrWdp -Session $s -Path '/api/os/devicefamily').DeviceType | Should -Be 'Windows.Holographic'
            $edge = Find-XrWdpPackage -Session $s -Like 'Microsoft.MicrosoftEdge*' | Select-Object -First 1
            Format-XrPackageVersion $edge.Version | Should -Be '140.0.1.0'
            (Start-XrWdpApp -Session $s -Package $edge).StatusCode | Should -Be 200

            $tmp = Join-Path ([IO.Path]::GetTempPath()) 'Hubfour.WhatsAppXR_1.0.0.0_ARM64.msix'
            [IO.File]::WriteAllBytes($tmp, [byte[]](1..64))
            $dep = Join-Path ([IO.Path]::GetTempPath()) 'Microsoft.VCLibs.ARM64.14.00.appx'
            [IO.File]::WriteAllBytes($dep, [byte[]](1..32))
            $res = Install-XrWdpPackage -Session $s -PackagePath $tmp -DependencyPaths @($dep) -TimeoutSeconds 30
            $res.Success | Should -BeTrue
            $own = Find-XrWdpPackage -Session $s -Like 'Hubfour.WhatsAppXR*' | Select-Object -First 1
            $own | Should -Not -BeNullOrEmpty
            (Start-XrWdpApp -Session $s -Package $own).StatusCode | Should -Be 200
            @(Get-XrWdpCrashDumps -Session $s).Count | Should -Be 0
            (Remove-XrWdpPackage -Session $s -PackageFullName $own.PackageFullName -Confirm:$false).StatusCode | Should -Be 200
            @(Find-XrWdpPackage -Session $s -Like 'Hubfour.WhatsAppXR*').Count | Should -Be 0
            Remove-Item $tmp, $dep -ErrorAction SilentlyContinue
        }
        finally { $s.Client.Dispose() }
    }
}
