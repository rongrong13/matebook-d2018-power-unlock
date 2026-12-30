[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
param(
    [ValidateSet('status', 'backup', 'apply', 'restore')]
    [string]$Action = 'status',

    [string]$Preset = '1.5',

    [ValidateRange(0, 100)]
    [double]$Watts = 0,

    [string]$ToolDir = '',

    [string]$H2ouveExe = '',

    [string]$BackupDir = '',

    [switch]$DryRun,

    [switch]$ForceUnsupportedModel
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

Import-Module (Join-Path $PSScriptRoot 'MateBookPower.Core.psm1') -Force

if ([string]::IsNullOrWhiteSpace($ToolDir)) {
    $ToolDir = if ([string]::IsNullOrWhiteSpace($env:MATEBOOK_H2OUVE_DIR)) {
        'C:\t\h2ouve'
    } else {
        $env:MATEBOOK_H2OUVE_DIR
    }
}
$ToolDir = [System.IO.Path]::GetFullPath($ToolDir)

if ([string]::IsNullOrWhiteSpace($H2ouveExe)) {
    $H2ouveExe = Join-Path $ToolDir 'H2OUVE-W-CONSOLEx64.exe'
} else {
    $H2ouveExe = [System.IO.Path]::GetFullPath($H2ouveExe)
}

if ([string]::IsNullOrWhiteSpace($BackupDir)) {
    $BackupDir = Join-Path $ToolDir 'backups'
} else {
    $BackupDir = [System.IO.Path]::GetFullPath($BackupDir)
}

$baselinePath = Join-Path $ToolDir 'power_baseline_original.txt'

function Assert-Administrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Run this script from an elevated PowerShell session.'
    }
}

function Assert-SupportedModel {
    if ($ForceUnsupportedModel) {
        return
    }

    try {
        $model = (Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop).Model
    } catch {
        throw "Unable to read the system model. Use -ForceUnsupportedModel only if you fully understand the risk."
    }

    if ([string]::IsNullOrWhiteSpace($model) -or $model -notmatch '(^|\s)MRC-WX0($|\s)') {
        throw "Unsupported model '$model'. This project is validated only for MateBook D 2018 MRC-WX0."
    }
}

function Assert-H2ouveAvailable {
    if (-not (Test-Path -LiteralPath $H2ouveExe -PathType Leaf)) {
        throw "H2OUVE executable not found: $H2ouveExe"
    }
    if (-not (Test-Path -LiteralPath $ToolDir -PathType Container)) {
        throw "H2OUVE tool directory not found: $ToolDir"
    }
}

function Invoke-H2ouve {
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$Arguments
    )

    Push-Location -LiteralPath $ToolDir
    try {
        $output = & $H2ouveExe @Arguments 2>&1
        $exitCode = $LASTEXITCODE
    } finally {
        Pop-Location
    }

    if ($exitCode -ne 0) {
        $detail = ($output | ForEach-Object { $_.ToString() }) -join "`n"
        if ($detail.Length -gt 800) {
            $detail = $detail.Substring($detail.Length - 800)
        }
        throw "H2OUVE failed with exit code $exitCode.`n$detail"
    }
}

function Read-CpuSetup {
    New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null
    $temporaryPath = Join-Path $BackupDir ('.cpu_setup_read_{0}.txt' -f [Guid]::NewGuid().ToString('N'))
    try {
        Invoke-H2ouve @('-gv', $temporaryPath, '-n', 'CpuSetup')
        if (-not (Test-Path -LiteralPath $temporaryPath -PathType Leaf)) {
            throw 'H2OUVE did not create the requested CpuSetup readback file.'
        }
        $text = [System.IO.File]::ReadAllText($temporaryPath)
        return [pscustomobject]@{
            Text = $text
            Parsed = ConvertFrom-CpuSetupText -Text $text
        }
    } finally {
        if (Test-Path -LiteralPath $temporaryPath) {
            Remove-Item -LiteralPath $temporaryPath -Force
        }
    }
}

function Write-TextFile {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [string]$Text
    )

    [System.IO.File]::WriteAllText($Path, $Text, [System.Text.Encoding]::ASCII)
}

function New-FullNvramBackup {
    New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null
    $stamp = Get-Date -Format 'yyyyMMdd_HHmmss_fff'
    $path = Join-Path $BackupDir ("all_backup_{0}.txt" -f $stamp)
    Invoke-H2ouve @('-gv', $path)
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw 'H2OUVE did not create the requested full NVRAM backup.'
    }
    return $path
}

Assert-Administrator
Assert-SupportedModel
Assert-H2ouveAvailable

switch ($Action) {
    'status' {
        $live = Read-CpuSetup
        $status = Get-PowerStatusFromCpuSetup -Data $live.Parsed.Data
        [pscustomobject]@{
            Model = 'MRC-WX0 / MateBook D 2018'
            PL1_mW = $status.Pl1Mw
            PL1_W = $status.Pl1W
            IMON_Auto = $status.ImonAuto
            IMON_Pct = $status.ImonPct
            IMON_Bytes = $status.ImonBytes
            Effective_W = $status.EffectiveW
        } | Format-List
    }

    'backup' {
        $live = Read-CpuSetup
        if (-not (Test-Path -LiteralPath $baselinePath)) {
            Write-TextFile -Path $baselinePath -Text $live.Text
        }
        $fullBackup = New-FullNvramBackup
        Write-Output "Baseline : $baselinePath"
        Write-Output "Full dump: $fullBackup"
        Write-Warning 'These files contain machine-specific data. Keep them local and never commit or upload them.'
    }

    'apply' {
        $target = Get-PowerPreset -Name $Preset -Watts $Watts
        $live = Read-CpuSetup
        $before = Get-PowerStatusFromCpuSetup -Data $live.Parsed.Data
        $patched = ConvertTo-PatchedCpuSetupText -Parsed $live.Parsed -Pl1Mw $target.Pl1Mw -ImonByte $target.ImonByte

        Write-Output ("Target   : {0}" -f $target.Label)
        Write-Output ("PL1      : {0} mW" -f $target.Pl1Mw)
        Write-Output ("IMON     : 0x{0:X2} ({1}%)" -f $target.ImonByte, $target.ImonByte)
        Write-Output ("Current  : PL1 {0} mW, IMON {1}%, effective {2} W" -f $before.Pl1Mw, $before.ImonPct, $before.EffectiveW)

        if ($DryRun) {
            Write-Output 'DryRun: no backup or NVRAM write was performed.'
            break
        }

        if (-not $PSCmdlet.ShouldProcess('CpuSetup PL1 and IMON Slope', 'Write BIOS NVRAM')) {
            Write-Output 'Cancelled.'
            break
        }

        New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null
        if (-not (Test-Path -LiteralPath $baselinePath)) {
            Write-TextFile -Path $baselinePath -Text $live.Text
            Write-Output "Baseline created: $baselinePath"
        } else {
            Write-Output "Baseline preserved: $baselinePath"
        }

        $fullBackup = New-FullNvramBackup
        Write-Output "Full backup: $fullBackup"

        $temporaryPath = Join-Path $BackupDir ('.cpu_setup_patch_{0}.txt' -f [Guid]::NewGuid().ToString('N'))
        try {
            Write-TextFile -Path $temporaryPath -Text $patched.Text
            Invoke-H2ouve @('-sv', $temporaryPath)
        } finally {
            if (Test-Path -LiteralPath $temporaryPath) {
                Remove-Item -LiteralPath $temporaryPath -Force
            }
        }

        $verified = Read-CpuSetup
        Test-CpuSetupPatch -Before $live.Parsed.Data -After $verified.Parsed.Data -Pl1Mw $target.Pl1Mw -ImonByte $target.ImonByte
        Write-Output 'Verification passed: target fields match and all other bytes are unchanged.'
        Write-Warning 'Restart Windows and validate cooling, temperature, stability, and wall power.'
    }

    'restore' {
        if (-not (Test-Path -LiteralPath $baselinePath -PathType Leaf)) {
            throw "Baseline not found: $baselinePath"
        }
        $baselineText = [System.IO.File]::ReadAllText($baselinePath)
        $baseline = ConvertFrom-CpuSetupText -Text $baselineText

        if (-not $PSCmdlet.ShouldProcess('CpuSetup', 'Restore the local baseline to BIOS NVRAM')) {
            Write-Output 'Cancelled.'
            break
        }

        $fullBackup = New-FullNvramBackup
        Write-Output "Pre-restore backup: $fullBackup"

        $temporaryPath = Join-Path $BackupDir ('.cpu_setup_restore_{0}.txt' -f [Guid]::NewGuid().ToString('N'))
        try {
            Write-TextFile -Path $temporaryPath -Text $baselineText
            Invoke-H2ouve @('-sv', $temporaryPath)
        } finally {
            if (Test-Path -LiteralPath $temporaryPath) {
                Remove-Item -LiteralPath $temporaryPath -Force
            }
        }

        $verified = Read-CpuSetup
        for ($index = 0; $index -lt $baseline.Data.Length; $index++) {
            if ($baseline.Data[$index] -ne $verified.Parsed.Data[$index]) {
                throw ("Restore verification failed at offset 0x{0:X}." -f $index)
            }
        }

        Write-Output 'Restore verification passed.'
        Write-Warning 'Restart Windows for the restored NVRAM values to take effect.'
    }
}
