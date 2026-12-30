$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

Import-Module (Join-Path (Split-Path -Parent $PSScriptRoot) 'tools\MateBookPower.Core.psm1') -Force

function Assert-True {
    param(
        [bool]$Condition,
        [string]$Message
    )
    if (-not $Condition) {
        throw "Assertion failed: $Message"
    }
}

function New-FixtureText {
    param([byte[]]$Data)

    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add('CpuSetup fixture')
    for ($offset = 0; $offset -lt $Data.Length; $offset += 16) {
        $count = [Math]::Min(16, $Data.Length - $offset)
        $bytes = for ($index = 0; $index -lt $count; $index++) {
            $Data[$offset + $index].ToString('X2')
        }
        $lines.Add(('{0:X8}: {1}' -f $offset, ($bytes -join ' ')))
    }
    return ($lines -join "`r`n") + "`r`n"
}

$passed = 0

$fixture = [byte[]](0..515 | ForEach-Object { [byte]($_ % 256) })
$fixture[0x10] = 0x98
$fixture[0x11] = 0x3A
$fixture[0x12] = 0x00
$fixture[0x13] = 0x00
$fixture[0x148] = 0x00
$fixture[0x149] = 0x00
$fixture[0x14A] = 0x00
$fixture[0x14B] = 0x00

$text = New-FixtureText -Data $fixture
$parsed = ConvertFrom-CpuSetupText -Text $text
Assert-True ($parsed.Data.Length -eq 0x204) 'fixture must parse to 0x204 bytes'
Assert-True ($parsed.Data[0x10] -eq 0x98) 'parsed PL1 low byte'
$passed++

$target = Get-PowerPreset -Name '1.5'
Assert-True ($target.Pl1Mw -eq 22500) '1.5 preset PL1'
Assert-True ($target.ImonByte -eq 0x43) '1.5 preset IMON'
$passed++

$custom = Get-PowerPreset -Name 'custom' -Watts 30
Assert-True ($custom.Pl1Mw -eq 30000) 'custom PL1 formula'
Assert-True ($custom.ImonByte -eq 0x32) 'custom IMON formula'
$passed++

$patched = ConvertTo-PatchedCpuSetupText -Parsed $parsed -Pl1Mw $target.Pl1Mw -ImonByte $target.ImonByte
$after = ConvertFrom-CpuSetupText -Text $patched.Text
Test-CpuSetupPatch -Before $parsed.Data -After $after.Data -Pl1Mw $target.Pl1Mw -ImonByte $target.ImonByte
Assert-True ($after.Data.Length -eq 0x204) 'patched data length'
Assert-True ($after.Data[0x14] -eq $fixture[0x14]) 'unrelated byte remains unchanged'
$passed++

$status = Get-PowerStatusFromCpuSetup -Data $after.Data
Assert-True ($status.Pl1Mw -eq 22500) 'status PL1 readback'
Assert-True ($status.ImonPct -eq 67) 'status IMON readback'
$passed++

$autoStatus = Get-PowerStatusFromCpuSetup -Data $fixture
Assert-True $autoStatus.ImonAuto 'zero IMON bytes mean automatic 100 percent'
Assert-True ($autoStatus.ImonPct -eq 100) 'automatic IMON percentage'
Assert-True ($autoStatus.EffectiveW -eq 15.0) 'factory effective power'
$passed++

$invalidRejected = $false
try {
    Get-PowerPreset -Name 'custom' -Watts 41 | Out-Null
} catch {
    $invalidRejected = $true
}
Assert-True $invalidRejected 'custom preset above 40 W must be rejected'
$passed++

$truncatedRejected = $false
try {
    ConvertFrom-CpuSetupText -Text "00000000: 00 01`n" | Out-Null
} catch {
    $truncatedRejected = $true
}
Assert-True $truncatedRejected 'truncated CpuSetup data must be rejected'
$passed++

Write-Output "Power core tests passed: $passed"
