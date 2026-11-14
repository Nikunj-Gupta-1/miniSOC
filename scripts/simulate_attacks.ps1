<#
.SYNOPSIS
    Safe, reversible attack simulation script for the miniSOC Windows Eval VM.

.DESCRIPTION
    Triggers 4 harmless security alerts for lab testing and course demonstrations:
      1. bruteforce  - Repeated failed logon attempts using a dummy user (Event ID 4625)
      2. powershell  - Harmless Base64-encoded PowerShell echo (Sysmon ID 1 / PS 4104)
      3. eicar       - Standard harmless EICAR antivirus test string (Defender / FIM)
      4. persistence - Temporary harmless Scheduled Task creation (Event ID 4698)

    ONLY run this inside an isolated lab VM (such as your VirtualBox Windows Eval VM).

.EXAMPLE
    .\simulate_attacks.ps1 -Scenario all -ConfirmLab

.EXAMPLE
    .\simulate_attacks.ps1 -Scenario powershell -ConfirmLab

.EXAMPLE
    .\simulate_attacks.ps1 -Cleanup -ConfirmLab
#>

[CmdletBinding()]
param(
    [ValidateSet("bruteforce", "powershell", "eicar", "persistence", "all")]
    [string]$Scenario = "all",

    [switch]$Cleanup,

    [switch]$ConfirmLab
)

$ErrorActionPreference = "Stop"
$TestDir = "C:\miniSOC_test"
$EicarPath = Join-Path $TestDir "eicar_test.txt"
$TaskName = "miniSOC_Demo_Task"

function Confirm-LabExecution {
    if ($ConfirmLab) {
        return
    }

    Write-Warning "SAFETY CHECK: This script simulates security alerts and is ONLY for an isolated lab VM."
    $answer = Read-Host "Type YES to confirm you are running this inside your miniSOC lab VM"
    if ($answer -ne "YES") {
        Write-Host "Aborted. Re-run with -ConfirmLab inside your lab VM." -ForegroundColor Yellow
        exit 1
    }
}

function Invoke-BruteForceTest {
    Write-Host "`n[1/4] Triggering safe failed-logon burst (Event ID 4625)..." -ForegroundColor Cyan
    try {
        Add-Type -AssemblyName System.DirectoryServices.AccountManagement
        $context = New-Object System.DirectoryServices.AccountManagement.PrincipalContext(
            [System.DirectoryServices.AccountManagement.ContextType]::Machine
        )

        for ($i = 1; $i -le 8; $i++) {
            $ok = $context.ValidateCredentials("miniSOC_fake_user", "WrongPass_$i!")
            Write-Host "  Attempt $i/8 -> Validated=$ok (expected False)"
            Start-Sleep -Milliseconds 300
        }
        Write-Host "  Done. Check Wazuh/OpenSearch for Event ID 4625 / multiple logon failures." -ForegroundColor Green
    }
    catch {
        Write-Warning "  Brute-force test encountered an issue: $($_.Exception.Message)"
    }
}

function Invoke-EncodedPowerShellTest {
    Write-Host "`n[2/4] Triggering harmless Base64-encoded PowerShell test..." -ForegroundColor Cyan
    $plainCommand = 'Write-Output "miniSOC harmless encoded PowerShell demo"'
    $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($plainCommand))

    $output = & powershell.exe -NoProfile -NonInteractive -EncodedCommand $encoded
    Write-Host "  PowerShell output: $output"
    Write-Host "  Done. Check Wazuh/OpenSearch for Sysmon Event ID 1 or PowerShell 4104." -ForegroundColor Green
}

function Invoke-EicarTest {
    Write-Host "`n[3/4] Writing harmless EICAR antivirus test file..." -ForegroundColor Cyan
    if (-not (Test-Path $TestDir)) {
        New-Item -ItemType Directory -Path $TestDir -Force | Out-Null
    }

    # Concatenated so static script scanners do not block the script itself before demo time.
    $eicarString = 'X5O!P%@AP[4\PZX54(P^)7CC)7}$' + 'EICAR-STANDARD-ANTIVIRUS-TEST-FILE!$H+H*'

    try {
        Set-Content -Path $EicarPath -Value $eicarString -Encoding Ascii -NoNewline
        Write-Host "  Wrote test file to $EicarPath (Windows Defender may quarantine it automatically)."
    }
    catch {
        Write-Host "  Write blocked/quarantined immediately by Windows Defender (this still generates an alert!)." -ForegroundColor Yellow
    }
    Write-Host "  Done. Check Wazuh/OpenSearch for Windows Defender / Syscheck FIM alerts." -ForegroundColor Green
}

function Invoke-PersistenceTest {
    Write-Host "`n[4/4] Creating temporary harmless Scheduled Task '$TaskName'..." -ForegroundColor Cyan
    $action = New-ScheduledTaskAction -Execute "cmd.exe" -Argument "/c echo miniSOC_demo_task"
    $trigger = New-ScheduledTaskTrigger -Once -At ((Get-Date).AddDays(1))

    Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Force | Out-Null
    Write-Host "  Registered task '$TaskName' (scheduled once tomorrow, harmless echo only)."
    Write-Host "  Done. Check Wazuh/OpenSearch for Event ID 4698 / schtasks activity." -ForegroundColor Green
}

function Invoke-LabCleanup {
    Write-Host "`nCleaning up miniSOC demo artifacts..." -ForegroundColor Cyan

    if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) {
        Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false
        Write-Host "  Removed scheduled task '$TaskName'." -ForegroundColor Green
    }

    if (Test-Path $EicarPath) {
        Remove-Item -Path $EicarPath -Force -ErrorAction SilentlyContinue
        Write-Host "  Removed $EicarPath." -ForegroundColor Green
    }

    if (Test-Path $TestDir) {
        Remove-Item -Path $TestDir -Recurse -Force -ErrorAction SilentlyContinue
        Write-Host "  Removed $TestDir." -ForegroundColor Green
    }

    Write-Host "Cleanup complete." -ForegroundColor Green
}

Confirm-LabExecution

if ($Cleanup) {
    Invoke-LabCleanup
    exit 0
}

switch ($Scenario) {
    "bruteforce"  { Invoke-BruteForceTest }
    "powershell"  { Invoke-EncodedPowerShellTest }
    "eicar"       { Invoke-EicarTest }
    "persistence" { Invoke-PersistenceTest }
    "all" {
        Invoke-BruteForceTest
        Invoke-EncodedPowerShellTest
        Invoke-EicarTest
        Invoke-PersistenceTest
    }
}

Write-Host "`nWait 30-60 seconds, then check the Wazuh/OpenSearch Dashboard." -ForegroundColor Yellow
Write-Host "When done investigating, run: .\simulate_attacks.ps1 -Cleanup -ConfirmLab" -ForegroundColor Yellow
