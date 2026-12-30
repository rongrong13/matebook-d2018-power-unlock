Set-StrictMode -Version Latest

$script:CpuSetupSize = 0x204
$script:Pl1Offset = 0x10
$script:ImonOffset = 0x148

function Get-PowerPreset {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name,

        [double]$Watts = 0
    )

    switch -Regex ($Name.ToLowerInvariant()) {
        '^1(\.0|\.0x|0|0x)$' {
            return [pscustomobject]@{
                Key = '1.0'
                Label = '1.0x factory'
                Pl1Mw = 15000
                ImonByte = [byte]0x00
                Watts = 15.0
            }
        }
        '^1\.33(x)?$' {
            return [pscustomobject]@{
                Key = '1.33'
                Label = '1.33x / about 20 W'
                Pl1Mw = 20160
                ImonByte = [byte]0x4B
                Watts = 20.0
            }
        }
        '^1\.5(x)?$' {
            return [pscustomobject]@{
                Key = '1.5'
                Label = '1.5x / about 22.4 W'
                Pl1Mw = 22500
                ImonByte = [byte]0x43
                Watts = 22.39
            }
        }
        '^1\.67(x)?$' {
            return [pscustomobject]@{
                Key = '1.67'
                Label = '1.67x / about 25 W'
                Pl1Mw = 25000
                ImonByte = [byte]0x3C
                Watts = 25.0
            }
        }
        '^2(\.0|\.0x|0|0x)$' {
            return [pscustomobject]@{
                Key = '2.0'
                Label = '2.0x / about 30 W'
                Pl1Mw = 30000
                ImonByte = [byte]0x32
                Watts = 30.0
            }
        }
        '^2\.33(x)?$' {
            return [pscustomobject]@{
                Key = '2.33'
                Label = '2.33x / about 35 W'
                Pl1Mw = 35000
                ImonByte = [byte]0x2B
                Watts = 34.88
            }
        }
        '^2\.67(x)?$' {
            return [pscustomobject]@{
                Key = '2.67'
                Label = '2.67x / about 40 W'
                Pl1Mw = 40000
                ImonByte = [byte]0x26
                Watts = 39.47
            }
        }
        '^custom$' {
            if ($Watts -lt 15 -or $Watts -gt 40) {
                throw 'Custom Watts must be between 15 and 40.'
            }
            $pl1 = [int][Math]::Round($Watts * 1000)
            $imon = [int][Math]::Round(1500 / $Watts)
            return [pscustomobject]@{
                Key = 'custom'
                Label = ('custom / {0} W' -f $Watts)
                Pl1Mw = $pl1
                ImonByte = [byte]$imon
                Watts = $Watts
            }
        }
        default {
            throw "Unknown preset '$Name'. Use 1.0, 1.33, 1.5, 1.67, 2.0, 2.33, 2.67, or custom."
        }
    }
}

function ConvertFrom-CpuSetupText {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Text
    )

    $rowPattern = [regex]'^(?<prefix>[ \t]*)(?<offset>[0-9A-Fa-f]{8}):(?<bytes>(?:[ \t]+[0-9A-Fa-f]{2}){1,16})[ \t]*$'
    $allLines = @($Text -split '\r?\n')
    $rows = [System.Collections.Generic.List[object]]::new()
    $data = [System.Collections.Generic.List[byte]]::new()

    for ($lineIndex = 0; $lineIndex -lt $allLines.Count; $lineIndex++) {
        $match = $rowPattern.Match($allLines[$lineIndex])
        if (-not $match.Success) {
            continue
        }

        $offset = [Convert]::ToInt32($match.Groups['offset'].Value, 16)
        if ($offset -ne $data.Count) {
            throw ("CpuSetup offsets are not contiguous: expected 0x{0:X}, found 0x{1:X}." -f $data.Count, $offset)
        }

        $tokens = @($match.Groups['bytes'].Value.Trim() -split '[ \t]+')
        if ($tokens.Count -gt 16) {
            throw 'A CpuSetup row contains more than 16 bytes.'
        }

        foreach ($token in $tokens) {
            $data.Add([Convert]::ToByte($token, 16))
        }

        $rows.Add([pscustomobject]@{
            Offset = $offset
            Prefix = $match.Groups['prefix'].Value
            ByteCount = $tokens.Count
            LineIndex = $lineIndex
        })
    }

    if ($data.Count -ne $script:CpuSetupSize) {
        throw ("Unexpected CpuSetup size: {0} bytes; expected {1} (0x204)." -f $data.Count, $script:CpuSetupSize)
    }

    return [pscustomobject]@{
        Data = $data.ToArray()
        Lines = $allLines
        Rows = $rows.ToArray()
        NewLine = if ($Text.Contains("`r`n")) { "`r`n" } else { "`n" }
    }
}

function ConvertTo-PatchedCpuSetupText {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [object]$Parsed,

        [Parameter(Mandatory = $true)]
        [int]$Pl1Mw,

        [Parameter(Mandatory = $true)]
        [byte]$ImonByte
    )

    if ($Pl1Mw -lt 15000 -or $Pl1Mw -gt 40000) {
        throw 'PL1 must stay between 15000 and 40000 mW.'
    }

    $patched = [byte[]]$Parsed.Data.Clone()
    $pl1Bytes = [BitConverter]::GetBytes([uint32]$Pl1Mw)
    [Array]::Copy($pl1Bytes, 0, $patched, $script:Pl1Offset, 4)
    for ($index = 0; $index -lt 4; $index++) {
        $patched[$script:ImonOffset + $index] = $ImonByte
    }

    $lines = [string[]]$Parsed.Lines.Clone()
    foreach ($row in $Parsed.Rows) {
        $builder = [System.Text.StringBuilder]::new()
        $null = $builder.Append($row.Prefix)
        $null = $builder.Append($row.Offset.ToString('X8'))
        $null = $builder.Append(':')
        for ($index = 0; $index -lt $row.ByteCount; $index++) {
            $value = $patched[$row.Offset + $index]
            $null = $builder.Append(' ')
            $null = $builder.Append($value.ToString('X2'))
        }
        $lines[$row.LineIndex] = $builder.ToString()
    }

    $newline = $Parsed.NewLine
    return [pscustomobject]@{
        Text = ($lines -join $newline) + $newline
        Data = $patched
    }
}

function Test-CpuSetupPatch {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [byte[]]$Before,

        [Parameter(Mandatory = $true)]
        [byte[]]$After,

        [Parameter(Mandatory = $true)]
        [int]$Pl1Mw,

        [Parameter(Mandatory = $true)]
        [byte]$ImonByte
    )

    if ($Before.Length -ne $script:CpuSetupSize -or $After.Length -ne $script:CpuSetupSize) {
        throw 'CpuSetup verification received an unexpected data length.'
    }

    $expected = [byte[]]$Before.Clone()
    $pl1Bytes = [BitConverter]::GetBytes([uint32]$Pl1Mw)
    [Array]::Copy($pl1Bytes, 0, $expected, $script:Pl1Offset, 4)
    for ($index = 0; $index -lt 4; $index++) {
        $expected[$script:ImonOffset + $index] = $ImonByte
    }

    for ($index = 0; $index -lt $script:CpuSetupSize; $index++) {
        if ($expected[$index] -ne $After[$index]) {
            throw ("CpuSetup verification failed at offset 0x{0:X}: expected 0x{1:X2}, found 0x{2:X2}." -f $index, $expected[$index], $After[$index])
        }
    }
}

function Get-PowerStatusFromCpuSetup {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [byte[]]$Data
    )

    if ($Data.Length -ne $script:CpuSetupSize) {
        throw 'Unexpected CpuSetup data length.'
    }

    $pl1Mw = [BitConverter]::ToUInt32($Data, $script:Pl1Offset)
    $imonBytes = @($Data[$script:ImonOffset], $Data[$script:ImonOffset + 1], $Data[$script:ImonOffset + 2], $Data[$script:ImonOffset + 3])
    $isAuto = $true
    foreach ($value in $imonBytes) {
        if ($value -ne 0) {
            $isAuto = $false
            break
        }
    }
    $imonPct = if ($isAuto) { 100 } else { [int]$imonBytes[0] }
    if ($imonPct -le 0) {
        throw 'IMON percentage must be greater than zero.'
    }
    $effectiveW = 15.0 / ($imonPct / 100.0)

    return [pscustomobject]@{
        Pl1Mw = $pl1Mw
        Pl1W = [Math]::Round($pl1Mw / 1000.0, 2)
        ImonAuto = $isAuto
        ImonPct = $imonPct
        EffectiveW = [Math]::Round($effectiveW, 2)
        ImonBytes = ($imonBytes | ForEach-Object { '0x{0:X2}' -f $_ }) -join ' '
    }
}

Export-ModuleMember -Function Get-PowerPreset, ConvertFrom-CpuSetupText, ConvertTo-PatchedCpuSetupText, Test-CpuSetupPatch, Get-PowerStatusFromCpuSetup
