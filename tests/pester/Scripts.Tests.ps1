#requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
BeforeDiscovery {
    $root = Resolve-Path (Join-Path $PSScriptRoot '..\..')
    $script:files = @(Get-ChildItem -Path $root -Recurse -Include '*.ps1', '*.psm1' -File |
            Where-Object { $_.FullName -notmatch '[\\/](node_modules|build|deployment)[\\/]' } |
            ForEach-Object { @{ Path = $_.FullName; Name = $_.FullName.Substring($root.Path.Length + 1) } })
}

Describe 'PowerShell sources' {
    It '<Name> parses without errors' -TestCases $script:files {
        param($Path, $Name)
        $tokens = $null; $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($Path, [ref]$tokens, [ref]$errors)
        @($errors).Count | Should -Be 0 -Because (($errors | ForEach-Object { "$($_.Extent.StartLineNumber): $($_.Message)" }) -join '; ')
    }
    It '<Name> is pure ASCII (Windows PowerShell 5.1 reads BOM-less files as ANSI)' -TestCases $script:files {
        param($Path, $Name)
        $bytes = [IO.File]::ReadAllBytes($Path)
        @($bytes | Where-Object { $_ -gt 127 }).Count | Should -Be 0
    }
}

Describe 'Starter' {
    It 'START_WHATSAPP_XR.cmd exists with CRLF line endings' {
        $p = Join-Path $PSScriptRoot '..\..\START_WHATSAPP_XR.cmd'
        $txt = [IO.File]::ReadAllText($p)
        $txt | Should -Match "`r`n"
        ($txt -replace "`r`n", '') | Should -Not -Match "`n"
    }
}

Describe 'Repository hygiene' {
    It 'no signing keys or session data are tracked' {
        $root = Resolve-Path (Join-Path $PSScriptRoot '..\..')
        $bad = @(Get-ChildItem $root -Recurse -File -Include '*.pfx', '*.p12', '*.jks', '*.keystore', '*.pvk', '*.pem', '*.key', '*.clixml' -ErrorAction SilentlyContinue |
                Where-Object { $_.FullName -notmatch '[\\/]node_modules[\\/]' })
        $bad.Count | Should -Be 0
    }
}
