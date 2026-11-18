<#
.SYNOPSIS
    Automated setup script to run INSIDE the Windows Evaluation Victim VM.

.DESCRIPTION
    Configures Windows Audit Policies, installs Microsoft Sysmon with the
    SwiftOnSecurity config, installs and registers the Wazuh 4.14 Agent,
    enables Sysmon + C:\miniSOC_test monitoring in ossec.conf, and stages
    simulate_attacks.ps1 in C:\miniSOC.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\scripts\setup_windows_victim.ps1 -WazuhServerIP 192.168.56.101
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$WazuhServerIP,

    [string]$AgentName = "win-eval-victim",
    [string]$WazuhAgentVersion = "4.14.0-1"
)

$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

function Assert-Administrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw "This script must be run from an elevated PowerShell (Run as Administrator)."
    }
}

function Enable-AuditPolicies {
    Write-Host "`n[1/5] Enabling Windows Security Audit Policies..." -ForegroundColor Cyan
    foreach ($subcat in @("Logon", "Account Management", "Scheduled Task")) {
        & auditpol /set /subcategory:"$subcat" /success:enable /failure:enable | Out-Null
        if ($LASTEXITCODE -ne 0) {
            throw "Failed to set auditpol for subcategory: $subcat"
        }
    }
    Write-Host "Audit policies enabled (Logon, Account Management, Scheduled Task)." -ForegroundColor Green
}

function Install-Sysmon {
    Write-Host "`n[2/5] Downloading and installing Sysmon..." -ForegroundColor Cyan
    $sysmonDir = "C:\Sysmon"
    $testDir = "C:\miniSOC_test"
    New-Item -ItemType Directory -Path $sysmonDir -Force | Out-Null
    New-Item -ItemType Directory -Path $testDir -Force | Out-Null

    $zipPath = Join-Path $sysmonDir "Sysmon.zip"
    $cfgPath = Join-Path $sysmonDir "sysmonconfig-export.xml"
    $exePath = Join-Path $sysmonDir "Sysmon64.exe"

    Invoke-WebRequest -Uri "https://download.sysinternals.com/files/Sysmon.zip" -OutFile $zipPath -UseBasicParsing
    Expand-Archive -Path $zipPath -DestinationPath $sysmonDir -Force
    Invoke-WebRequest -Uri "https://raw.githubusercontent.com/SwiftOnSecurity/sysmon-config/master/sysmonconfig-export.xml" -OutFile $cfgPath -UseBasicParsing

    $existingSysmon = Get-Service -Name "Sysmon64", "Sysmon" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($existingSysmon) {
        Write-Host "Sysmon already installed ($($existingSysmon.Name)); updating configuration..." -ForegroundColor Yellow
        & $exePath -accepteula -c $cfgPath
    } else {
        Write-Host "Installing Sysmon64 with SwiftOnSecurity config..."
        & $exePath -accepteula -i $cfgPath
    }
    if ($LASTEXITCODE -ne 0) {
        throw "Sysmon installation/configuration failed with exit code $LASTEXITCODE."
    }
    Write-Host "Sysmon is active." -ForegroundColor Green
}

function Install-WazuhAgent {
    Write-Host "`n[3/5] Installing Wazuh Agent ($WazuhAgentVersion) -> $WazuhServerIP ..." -ForegroundColor Cyan
    $confPath = "C:\Program Files (x86)\ossec-agent\ossec.conf"
    $svc = Get-Service -Name "WazuhSvc" -ErrorAction SilentlyContinue

    if ($svc -and (Test-Path $confPath)) {
        Write-Host "Wazuh Agent is already installed. Skipping MSI installation." -ForegroundColor Green
        return
    }

    $msiUrl = "https://packages.wazuh.com/4.x/windows/wazuh-agent-$WazuhAgentVersion.msi"
    $msiPath = Join-Path $env:TEMP "wazuh-agent.msi"
    Invoke-WebRequest -Uri $msiUrl -OutFile $msiPath -UseBasicParsing

    $msiArgs = "/i `"$msiPath`" /q WAZUH_MANAGER=`"$WazuhServerIP`" WAZUH_AGENT_NAME=`"$AgentName`""
    $proc = Start-Process -FilePath "msiexec.exe" -ArgumentList $msiArgs -Wait -PassThru
    if ($proc.ExitCode -ne 0) {
        throw "Wazuh Agent MSI installer failed with exit code $($proc.ExitCode)."
    }
    Write-Host "Wazuh Agent installed and registered as '$AgentName'." -ForegroundColor Green
}

function Update-WazuhConfig {
    Write-Host "`n[4/5] Configuring ossec.conf for Sysmon and C:\miniSOC_test FIM..." -ForegroundColor Cyan
    $confPath = "C:\Program Files (x86)\ossec-agent\ossec.conf"
    if (-not (Test-Path $confPath)) {
        throw "Wazuh config not found at $confPath"
    }

    $xml = Get-Content -Path $confPath -Raw
    $additions = @()

    if ($xml -notmatch "Microsoft-Windows-Sysmon/Operational") {
        $additions += @"
  <localfile>
    <location>Microsoft-Windows-Sysmon/Operational</location>
    <log_format>eventchannel</log_format>
  </localfile>
"@
    } else {
        Write-Host "Sysmon eventchannel already configured in ossec.conf." -ForegroundColor Green
    }

    if ($xml -notmatch [regex]::Escape("C:\miniSOC_test")) {
        $additions += @"
  <syscheck>
    <directories check_all="yes" realtime="yes">C:\miniSOC_test</directories>
  </syscheck>
"@
    } else {
        Write-Host "C:\miniSOC_test FIM already configured in ossec.conf." -ForegroundColor Green
    }

    if ($additions.Count -gt 0) {
        $block = ($additions -join "`r`n") + "`r`n</ossec_config>"
        $lastIdx = $xml.LastIndexOf("</ossec_config>")
        if ($lastIdx -lt 0) {
            throw "Could not find closing </ossec_config> tag in $confPath"
        }
        $updated = $xml.Substring(0, $lastIdx) + $block + $xml.Substring($lastIdx + "</ossec_config>".Length)
        Set-Content -Path $confPath -Value $updated -Encoding UTF8
        Write-Host "Updated $confPath." -ForegroundColor Green
    }

    $svc = Get-Service -Name "WazuhSvc" -ErrorAction SilentlyContinue
    if (-not $svc) {
        throw "WazuhSvc service not found after installation."
    }
    if ($svc.Status -eq "Running") {
        Restart-Service -Name "WazuhSvc"
    } else {
        Start-Service -Name "WazuhSvc"
    }
    Write-Host "WazuhSvc is $((Get-Service -Name 'WazuhSvc').Status)." -ForegroundColor Green
}

function Stage-AttackSimulator {
    Write-Host "`n[5/5] Staging simulate_attacks.ps1 in C:\miniSOC..." -ForegroundColor Cyan
    $labDir = "C:\miniSOC"
    New-Item -ItemType Directory -Path $labDir -Force | Out-Null
    $scriptPath = Join-Path $labDir "simulate_attacks.ps1"
    $rawUrl = "https://raw.githubusercontent.com/Nikunj-Gupta-1/miniSOC/main/scripts/simulate_attacks.ps1"

    Invoke-WebRequest -Uri $rawUrl -OutFile $scriptPath -UseBasicParsing
    Write-Host "Staged $scriptPath." -ForegroundColor Green
}

Assert-Administrator
Enable-AuditPolicies
Install-Sysmon
Install-WazuhAgent
Update-WazuhConfig
Stage-AttackSimulator

Write-Host "`n=== Windows Victim VM Setup Complete ===" -ForegroundColor Cyan
Write-Host "Verify connection to Wazuh Manager ($WazuhServerIP:1514) and run:"
Write-Host "  powershell -ExecutionPolicy Bypass -File C:\miniSOC\simulate_attacks.ps1 -Scenario all -ConfirmLab" -ForegroundColor Yellow
