#requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\..\src\shared\powershell\WhatsAppXR.Adb.psm1') -Force
}

Describe 'ConvertFrom-XrAdbDevices' {
    It 'parses device, unauthorized and offline entries (synthetic sample)' {
        $txt = @"
* daemon not running; starting now at tcp:5037
* daemon started successfully
List of devices attached
2G0YC5ZG8V0123         device usb:1-1 product:eureka model:Quest_3 device:eureka transport_id:3
1WMHH000000000         unauthorized usb:1-2 transport_id:4
emulator-5554          offline transport_id:5

"@
        $d = @(ConvertFrom-XrAdbDevices -Text $txt)
        $d.Count | Should -Be 3
        $d[0].Serial | Should -Be '2G0YC5ZG8V0123'
        $d[0].State | Should -Be 'device'
        $d[0].Model | Should -Be 'Quest_3'
        $d[0].Product | Should -Be 'eureka'
        $d[0].TransportId | Should -Be '3'
        $d[1].State | Should -Be 'unauthorized'
        $d[2].State | Should -Be 'offline'
    }
    It 'returns nothing for an empty list' {
        @(ConvertFrom-XrAdbDevices -Text "List of devices attached`r`n`r`n").Count | Should -Be 0
    }
}

Describe 'ConvertFrom-XrGetprop' {
    It 'parses key/value pairs' {
        $h = ConvertFrom-XrGetprop -Text "[ro.product.model]: [Quest 3]`n[ro.build.version.sdk]: [34]`n[ro.product.cpu.abilist]: [arm64-v8a]"
        $h['ro.product.model'] | Should -Be 'Quest 3'
        $h['ro.build.version.sdk'] | Should -Be '34'
        $h['ro.product.cpu.abilist'] | Should -Be 'arm64-v8a'
    }
}

Describe 'ConvertFrom-XrPackageList' {
    It 'strips the package: prefix and CR' {
        $p = @(ConvertFrom-XrPackageList -Text "package:com.whatsapp`r`npackage:com.oculus.browser`r`n")
        $p | Should -Be @('com.whatsapp', 'com.oculus.browser')
    }
    It 'pipes element-wise into Where-Object' {
        @(ConvertFrom-XrPackageList -Text "package:a.b`npackage:com.whatsapp" | Where-Object { $_ -match 'whatsapp' }) | Should -Be @('com.whatsapp')
    }
}

Describe 'ConvertFrom-XrQueryActivities' {
    It 'returns only component names' {
        $txt = "priority=0 preferredOrder=0 match=0x108000 specificIndex=-1 isDefault=false`ncom.whatsapp/.ContactPicker`ncom.oculus.browser/com.oculus.browser.Share`n"
        @(ConvertFrom-XrQueryActivities -Text $txt) | Should -Be @('com.whatsapp/.ContactPicker', 'com.oculus.browser/com.oculus.browser.Share')
    }
}
