#requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\..\src\shared\powershell\WhatsAppXR.Common.psm1') -Force
}

Describe 'Protect-XrText (privacy redaction)' {
    It 'masks international phone numbers' {
        Protect-XrText 'Nachricht an +43 664 1234567 gesendet' | Should -Not -Match '1234567'
    }
    It 'masks long digit runs (local phone numbers)' {
        Protect-XrText 'call 06641234567 now' | Should -Be 'call <redacted-digits> now'
    }
    It 'masks WhatsApp JIDs' {
        Protect-XrText 'jid 4366412345@s.whatsapp.net and 1203630@g.us' | Should -Not -Match 'whatsapp\.net|g\.us'
    }
    It 'masks credentials in key=value form' {
        $t = Protect-XrText 'user=dev password=Geheim123 token: abc.def'
        $t | Should -Not -Match 'Geheim123'
        $t | Should -Not -Match 'abc\.def'
        $t | Should -Match 'user=dev'
    }
    It 'masks Authorization headers' {
        Protect-XrText 'Authorization: Basic YXV0by11OnB3' | Should -Not -Match 'YXV0'
    }
    It 'keeps version numbers, build numbers and hex thumbprints' {
        $s = 'build 22621.4317 Edge 140.0.3485.54 SHA-256 A1B2C3D4E5F60718293A4B5C6D7E8F90A1B2C3D4E5F60718293A4B5C6D7E8F90'
        Protect-XrText $s | Should -Be $s
    }
    It 'handles null and empty' {
        Protect-XrText '' | Should -Be ''
    }
}

Describe 'Hide-XrSerial' {
    It 'keeps 4 characters' { Hide-XrSerial '2G0YC5ZG8V0123' | Should -Be '2G0Y**********' }
    It 'masks short serials completely' { Hide-XrSerial 'abc' | Should -Be '****' }
}

Describe 'ConvertTo-XrMarkdownTable' {
    It 'renders rows and escapes pipes' {
        $md = ConvertTo-XrMarkdownTable -Results @([pscustomobject]@{ Area = 'A'; Check = 'C'; Status = 'PASS'; Detail = 'x|y' })
        $md | Should -Match '\| A \| C \| PASS \| x/y \|'
    }
    It 'accepts an empty result set' {
        ConvertTo-XrMarkdownTable -Results @() | Should -Match 'Bereich'
    }
}

Describe 'Repository configuration' {
    It 'example config is valid JSON with all sections' {
        $cfg = Get-Content (Join-Path $PSScriptRoot '..\..\config\whatsapp_xr.example.json') -Raw | ConvertFrom-Json
        $cfg.hololens2 | Should -Not -BeNullOrEmpty
        $cfg.metaquest3 | Should -Not -BeNullOrEmpty
        $cfg.probe.port | Should -BeGreaterThan 1024
    }
}
