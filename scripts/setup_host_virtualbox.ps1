<#
.SYNOPSIS
    Automated VirtualBox host setup helper for the miniSOC lab on Windows.

.DESCRIPTION
    Checks Windows host prerequisites, installs VirtualBox and Python 3 via winget
    if missing, configures the VirtualBox Host-Only network (192.168.56.0/24),
    creates the 'wazuh-server' (Ubuntu) and 'win-eval-victim' (Windows) VMs,
    and saves 'Clean-Baseline' snapshots.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\scripts\setup_host_virtualbox.ps1 -Action Check

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\scripts\setup_host_virtualbox.ps1 -Action All -UbuntuIsoPath "C:\ISOs\ubuntu-24.04-live-server-amd64.iso" -WindowsIsoPath "C:\ISOs\Win11_Eval.iso"
#>

[CmdletBinding()]
param(
    [ValidateSet("Check", "InstallPrereqs", "SetupNetwork", "CreateUbuntuVM", "CreateWindowsVM", "TakeSnapshots", "Status", "All")]
    [string]$Action = "Check",

    [string]$UbuntuIsoPath = "",
    [string]$WindowsIsoPath = "",

    [int]$UbuntuRamMB = 0,
    [int]$WindowsRamMB = 0,

    [string]$VmBaseDir = "$env:USERPROFILE\VirtualBox VMs",

    [switch]$UnattendedUbuntu,
    [string]$UbuntuUser = "socadmin",
    [string]$UbuntuPassword = "socadmin"
)

$ErrorActionPreference = "Stop"

function Get-VBoxManagePath {
    $cmd = Get-Command "VBoxManage" -ErrorAction SilentlyContinue
    if ($cmd) {
        return $cmd.Source
    }

    $defaultPaths = @(
        "C:\Program Files\Oracle\VirtualBox\VBoxManage.exe",
        "${env:ProgramFiles}\Oracle\VirtualBox\VBoxManage.exe"
    )
    foreach ($candidate in $defaultPaths) {
        if ($candidate -and (Test-Path $candidate)) {
            return $candidate
        }
    }

    return $null
}

function Invoke-VBox {
    param(
        [Parameter(Mandatory = $true)]
        [string]$VBoxManage,
        [Parameter(Mandatory = $true)]
        [string[]]$VBoxArgs,
        [switch]$AllowFailure
    )

    $output = & $VBoxManage @VBoxArgs 2>&1
    if ($LASTEXITCODE -ne 0 -and -not $AllowFailure) {
        $joined = $VBoxArgs -join " "
        $text = ($output | Out-String).Trim()
        throw "VBoxManage failed ($joined): $text"
    }
    return $output
}

function Get-HostRamGB {
    $cs = Get-CimInstance -ClassName Win32_ComputerSystem
    return [math]::Round($cs.TotalPhysicalMemory / 1GB, 1)
}

function Get-ResolvedRamBudget {
    $ramGB = Get-HostRamGB
    $recUbuntu = if ($ramGB -ge 24) { 8192 } else { 6144 }
    $recWindows = if ($ramGB -ge 24) { 6144 } else { 4096 }

    return [PSCustomObject]@{
        HostRamGB     = $ramGB
        UbuntuRamMB   = if ($UbuntuRamMB -gt 0) { $UbuntuRamMB } else { $recUbuntu }
        WindowsRamMB  = if ($WindowsRamMB -gt 0) { $WindowsRamMB } else { $recWindows }
    }
}

function Invoke-HostCheck {
    Write-Host "`n=== miniSOC Windows Host Readiness Check ===" -ForegroundColor Cyan

    $budget = Get-ResolvedRamBudget
    $driveC = Get-PSDrive -Name C -ErrorAction SilentlyContinue
    $freeDiskGB = if ($driveC) { [math]::Round($driveC.Free / 1GB, 1) } else { 0 }

    $cpu = Get-CimInstance -ClassName Win32_Processor | Select-Object -First 1
    $virtEnabled = $cpu.VirtualizationFirmwareEnabled
    $hypervisorPresent = (Get-CimInstance -ClassName Win32_ComputerSystem).HypervisorPresent

    $pythonCmd = Get-Command "python" -ErrorAction SilentlyContinue
    if (-not $pythonCmd) {
        $pythonCmd = Get-Command "py" -ErrorAction SilentlyContinue
    }
    $pythonVersion = if ($pythonCmd) {
        (& $pythonCmd.Source --version 2>&1 | Out-String).Trim()
    } else {
        "Not installed"
    }

    $vboxPath = Get-VBoxManagePath
    $vboxStatus = if ($vboxPath) {
        $ver = (& $vboxPath --version 2>&1 | Out-String).Trim()
        "Installed ($ver) at $vboxPath"
    } else {
        "Not installed"
    }

    Write-Host ("Host RAM:              {0} GB" -f $budget.HostRamGB)
    Write-Host ("Free Space on C::      {0} GB (Recommended: ~100 GB)" -f $freeDiskGB)
    Write-Host ("CPU Firmware Virt:     {0}" -f $virtEnabled)
    Write-Host ("Hypervisor Active:     {0}" -f $hypervisorPresent)
    Write-Host ("Python:                {0}" -f $pythonVersion)
    Write-Host ("VirtualBox:            {0}" -f $vboxStatus)
    Write-Host ("VM RAM Budget:         wazuh-server={0} MB, win-eval-victim={1} MB" -f $budget.UbuntuRamMB, $budget.WindowsRamMB) -ForegroundColor Green

    if ($budget.HostRamGB -lt 15) {
        Write-Warning "Host has less than 16 GB RAM. Running both VMs simultaneously may be tight."
    }
    if ($freeDiskGB -lt 80) {
        Write-Warning "Less than 80 GB free on C:. Consider placing VMs on another drive with -VmBaseDir."
    }
    if ($virtEnabled -eq $false) {
        Write-Warning "Hardware virtualization appears disabled in BIOS/UEFI. Enable Intel VT-x or AMD-V before starting VMs."
    }
}

function Install-Prerequisites {
    Write-Host "`n=== Checking & Installing Prerequisites ===" -ForegroundColor Cyan

    $winget = Get-Command "winget" -ErrorAction SilentlyContinue
    $vboxPath = Get-VBoxManagePath

    if (-not $vboxPath) {
        if (-not $winget) {
            throw "VirtualBox is missing and winget is unavailable. Install VirtualBox from https://www.virtualbox.org/wiki/Downloads"
        }
        Write-Host "Installing Oracle VirtualBox via winget..." -ForegroundColor Yellow
        & winget install --id Oracle.VirtualBox -e --accept-package-agreements --accept-source-agreements
        if ($LASTEXITCODE -ne 0) {
            throw "winget failed to install Oracle.VirtualBox (exit code $LASTEXITCODE)."
        }
    } else {
        Write-Host "VirtualBox already installed: $vboxPath" -ForegroundColor Green
    }

    $pythonCmd = Get-Command "python" -ErrorAction SilentlyContinue
    if (-not $pythonCmd) {
        if (-not $winget) {
            throw "Python 3 is missing and winget is unavailable. Install Python 3 from https://www.python.org/downloads/"
        }
        Write-Host "Installing Python 3.12 via winget..." -ForegroundColor Yellow
        & winget install --id Python.Python.3.12 -e --accept-package-agreements --accept-source-agreements
        if ($LASTEXITCODE -ne 0) {
            throw "winget failed to install Python.Python.3.12 (exit code $LASTEXITCODE)."
        }
    } else {
        $ver = (& $pythonCmd.Source --version 2>&1 | Out-String).Trim()
        Write-Host "Python already installed: $ver" -ForegroundColor Green
    }
}

function Get-HostOnlyInterfaces {
    param([string]$VBoxManage)

    $lines = Invoke-VBox -VBoxManage $VBoxManage -VBoxArgs @("list", "hostonlyifs")
    $interfaces = @()
    $current = @{}

    foreach ($rawLine in $lines) {
        $line = "$rawLine".Trim()
        if ([string]::IsNullOrWhiteSpace($line)) {
            if ($current.Count -gt 0) {
                $interfaces += [PSCustomObject]$current
                $current = @{}
            }
            continue
        }
        if ($line -match "^([^:]+):\s*(.*)$") {
            $key = $matches[1].Trim()
            $val = $matches[2].Trim()
            $current[$key] = $val
        }
    }
    if ($current.Count -gt 0) {
        $interfaces += [PSCustomObject]$current
    }
    return $interfaces
}

function Setup-HostOnlyNetwork {
    $vbox = Get-VBoxManagePath
    if (-not $vbox) {
        throw "VBoxManage not found. Run -Action InstallPrereqs first."
    }

    Write-Host "`n=== Configuring VirtualBox Host-Only Network (192.168.56.0/24) ===" -ForegroundColor Cyan

    $interfaces = Get-HostOnlyInterfaces -VBoxManage $vbox
    $targetIf = $interfaces | Where-Object { $_.IPAddress -eq "192.168.56.1" } | Select-Object -First 1

    if (-not $targetIf) {
        if ($interfaces.Count -gt 0) {
            $targetIf = $interfaces | Select-Object -First 1
            $adapterName = $targetIf.Name
            Write-Host "Configuring existing Host-Only adapter '$adapterName' to 192.168.56.1/24..." -ForegroundColor Yellow
        } else {
            Write-Host "Creating a new VirtualBox Host-Only adapter..." -ForegroundColor Yellow
            $createOut = (Invoke-VBox -VBoxManage $vbox -VBoxArgs @("hostonlyif", "create") | Out-String)
            if ($createOut -match "Interface '([^']+)'") {
                $adapterName = $matches[1]
            } else {
                $adapterName = (Get-HostOnlyInterfaces -VBoxManage $vbox | Select-Object -Last 1).Name
            }
        }
        Invoke-VBox -VBoxManage $vbox -VBoxArgs @(
            "hostonlyif", "ipconfig", $adapterName,
            "--ip", "192.168.56.1",
            "--netmask", "255.255.255.0"
        ) | Out-Null
    } else {
        $adapterName = $targetIf.Name
        Write-Host "Found Host-Only adapter '$adapterName' at 192.168.56.1" -ForegroundColor Green
    }

    $dhcpLines = (Invoke-VBox -VBoxManage $vbox -VBoxArgs @("list", "dhcpservers") | Out-String)
    $expectedNetName = "HostInterfaceNetworking-$adapterName"
    $dhcpSubcmd = if ($dhcpLines -match [regex]::Escape($expectedNetName)) { "modify" } else { "add" }

    Write-Host "Ensuring DHCP server is enabled on '$adapterName' (192.168.56.101 - 192.168.56.254)..."
    Invoke-VBox -VBoxManage $vbox -VBoxArgs @(
        "dhcpserver", $dhcpSubcmd,
        "--interface=$adapterName",
        "--server-ip=192.168.56.100",
        "--netmask=255.255.255.0",
        "--lower-ip=192.168.56.101",
        "--upper-ip=192.168.56.254",
        "--enable"
    ) | Out-Null

    Write-Host "Host-Only network ready on '$adapterName'." -ForegroundColor Green
    return $adapterName
}

function Test-VmExists {
    param(
        [string]$VBoxManage,
        [string]$VmName
    )
    $vms = Invoke-VBox -VBoxManage $VBoxManage -VBoxArgs @("list", "vms")
    foreach ($line in $vms) {
        if ("$line" -match ('^"' + [regex]::Escape($VmName) + '"\s')) {
            return $true
        }
    }
    return $false
}

function Ensure-Directory {
    param([string]$Path)
    if (-not (Test-Path $Path)) {
        New-Item -ItemType Directory -Path $Path -Force | Out-Null
    }
}

function New-WazuhUbuntuVM {
    param([string]$HostOnlyAdapter)

    $vbox = Get-VBoxManagePath
    if (-not $vbox) {
        throw "VBoxManage not found. Run -Action InstallPrereqs first."
    }

    $vmName = "wazuh-server"
    Write-Host "`n=== Creating VM #1: $vmName (Ubuntu Server + Wazuh) ===" -ForegroundColor Cyan

    if (Test-VmExists -VBoxManage $vbox -VmName $vmName) {
        Write-Host "VM '$vmName' already exists. Skipping creation." -ForegroundColor Green
        return
    }

    if (-not $HostOnlyAdapter) {
        $HostOnlyAdapter = Setup-HostOnlyNetwork
    }

    $budget = Get-ResolvedRamBudget
    $ramMB = $budget.UbuntuRamMB

    Ensure-Directory -Path $VmBaseDir
    $vmDir = Join-Path $VmBaseDir $vmName
    Ensure-Directory -Path $vmDir
    $vdiPath = Join-Path $vmDir "$vmName.vdi"

    Invoke-VBox -VBoxManage $vbox -VBoxArgs @(
        "createvm", "--name", $vmName,
        "--ostype", "Ubuntu_64",
        "--basefolder", $VmBaseDir,
        "--register"
    ) | Out-Null

    Invoke-VBox -VBoxManage $vbox -VBoxArgs @(
        "modifyvm", $vmName,
        "--memory", "$ramMB",
        "--cpus", "4",
        "--vram", "16",
        "--graphicscontroller", "vmsvga",
        "--rtcuseutc", "on",
        "--nic1", "nat",
        "--natpf1", "guestssh,tcp,127.0.0.1,2222,,22",
        "--nic2", "hostonly",
        "--hostonlyadapter2", $HostOnlyAdapter
    ) | Out-Null

    if (-not (Test-Path $vdiPath)) {
        Write-Host "Creating 50 GB dynamic virtual disk at $vdiPath..."
        Invoke-VBox -VBoxManage $vbox -VBoxArgs @(
            "createmedium", "disk",
            "--filename", $vdiPath,
            "--size", "51200",
            "--format", "VDI"
        ) | Out-Null
    }

    Invoke-VBox -VBoxManage $vbox -VBoxArgs @("storagectl", $vmName, "--name", "SATA Controller", "--add", "sata", "--controller", "IntelAhci") | Out-Null
    Invoke-VBox -VBoxManage $vbox -VBoxArgs @("storageattach", $vmName, "--storagectl", "SATA Controller", "--port", "0", "--device", "0", "--type", "hdd", "--medium", $vdiPath) | Out-Null
    Invoke-VBox -VBoxManage $vbox -VBoxArgs @("storagectl", $vmName, "--name", "IDE Controller", "--add", "ide") | Out-Null

    if ($UbuntuIsoPath) {
        if (-not (Test-Path $UbuntuIsoPath)) {
            throw "Ubuntu ISO not found at: $UbuntuIsoPath"
        }
        Write-Host "Attaching Ubuntu ISO: $UbuntuIsoPath"
        Invoke-VBox -VBoxManage $vbox -VBoxArgs @("storageattach", $vmName, "--storagectl", "IDE Controller", "--port", "0", "--device", "0", "--type", "dvddrive", "--medium", $UbuntuIsoPath) | Out-Null

        if ($UnattendedUbuntu) {
            Write-Host "Configuring VirtualBox unattended Ubuntu installation (user: $UbuntuUser)..." -ForegroundColor Yellow
            Invoke-VBox -VBoxManage $vbox -VBoxArgs @(
                "unattended", "install", $vmName,
                "--iso=$UbuntuIsoPath",
                "--user=$UbuntuUser",
                "--password=$UbuntuPassword",
                "--full-user-name=SOC Admin",
                "--hostname=wazuh-server.local"
            ) | Out-Null
        }
    } else {
        Write-Warning "No -UbuntuIsoPath provided. Attach your Ubuntu 24.04 Server ISO before starting '$vmName'."
    }

    Write-Host "VM '$vmName' created (RAM: ${ramMB} MB, 4 vCPU, NAT + Host-Only '$HostOnlyAdapter')." -ForegroundColor Green
    Write-Host "Start it with: & `"$vbox`" startvm `"$vmName`"" -ForegroundColor Gray
}

function New-WindowsVictimVM {
    param([string]$HostOnlyAdapter)

    $vbox = Get-VBoxManagePath
    if (-not $vbox) {
        throw "VBoxManage not found. Run -Action InstallPrereqs first."
    }

    $vmName = "win-eval-victim"
    Write-Host "`n=== Creating VM #2: $vmName (Windows Eval Victim) ===" -ForegroundColor Cyan

    if (Test-VmExists -VBoxManage $vbox -VmName $vmName) {
        Write-Host "VM '$vmName' already exists. Skipping creation." -ForegroundColor Green
        return
    }

    if (-not $HostOnlyAdapter) {
        $HostOnlyAdapter = Setup-HostOnlyNetwork
    }

    $budget = Get-ResolvedRamBudget
    $ramMB = $budget.WindowsRamMB

    Ensure-Directory -Path $VmBaseDir
    $vmDir = Join-Path $VmBaseDir $vmName
    Ensure-Directory -Path $vmDir
    $vdiPath = Join-Path $vmDir "$vmName.vdi"

    Invoke-VBox -VBoxManage $vbox -VBoxArgs @(
        "createvm", "--name", $vmName,
        "--ostype", "Windows10_64",
        "--basefolder", $VmBaseDir,
        "--register"
    ) | Out-Null

    Invoke-VBox -VBoxManage $vbox -VBoxArgs @(
        "modifyvm", $vmName,
        "--memory", "$ramMB",
        "--cpus", "2",
        "--vram", "128",
        "--clipboard-mode", "bidirectional",
        "--draganddrop", "bidirectional",
        "--nic1", "nat",
        "--nic2", "hostonly",
        "--hostonlyadapter2", $HostOnlyAdapter
    ) | Out-Null

    if (-not (Test-Path $vdiPath)) {
        Write-Host "Creating 50 GB dynamic virtual disk at $vdiPath..."
        Invoke-VBox -VBoxManage $vbox -VBoxArgs @(
            "createmedium", "disk",
            "--filename", $vdiPath,
            "--size", "51200",
            "--format", "VDI"
        ) | Out-Null
    }

    Invoke-VBox -VBoxManage $vbox -VBoxArgs @("storagectl", $vmName, "--name", "SATA Controller", "--add", "sata", "--controller", "IntelAhci") | Out-Null
    Invoke-VBox -VBoxManage $vbox -VBoxArgs @("storageattach", $vmName, "--storagectl", "SATA Controller", "--port", "0", "--device", "0", "--type", "hdd", "--medium", $vdiPath) | Out-Null

    if ($WindowsIsoPath) {
        if (-not (Test-Path $WindowsIsoPath)) {
            throw "Windows ISO not found at: $WindowsIsoPath"
        }
        Write-Host "Attaching Windows Evaluation ISO: $WindowsIsoPath"
        Invoke-VBox -VBoxManage $vbox -VBoxArgs @("storageattach", $vmName, "--storagectl", "SATA Controller", "--port", "1", "--device", "0", "--type", "dvddrive", "--medium", $WindowsIsoPath) | Out-Null
    } else {
        Write-Warning "No -WindowsIsoPath provided. Attach your Windows 10/11 Evaluation ISO before starting '$vmName'."
    }

    Write-Host "VM '$vmName' created (RAM: ${ramMB} MB, 2 vCPU, NAT + Host-Only '$HostOnlyAdapter')." -ForegroundColor Green
    Write-Host "Start it with: & `"$vbox`" startvm `"$vmName`"" -ForegroundColor Gray
}

function New-CleanSnapshots {
    $vbox = Get-VBoxManagePath
    if (-not $vbox) {
        throw "VBoxManage not found."
    }

    Write-Host "`n=== Taking 'Clean-Baseline' Snapshots ===" -ForegroundColor Cyan
    foreach ($vmName in @("wazuh-server", "win-eval-victim")) {
        if (-not (Test-VmExists -VBoxManage $vbox -VmName $vmName)) {
            Write-Warning "VM '$vmName' does not exist yet; skipping snapshot."
            continue
        }

        $snaps = (Invoke-VBox -VBoxManage $vbox -VBoxArgs @("snapshot", $vmName, "list", "--machinereadable") -AllowFailure | Out-String)
        if ($snaps -match 'SnapshotName.*="Clean-Baseline"') {
            Write-Host "Snapshot 'Clean-Baseline' already exists for '$vmName'." -ForegroundColor Green
            continue
        }

        Write-Host "Taking snapshot 'Clean-Baseline' for '$vmName'..."
        Invoke-VBox -VBoxManage $vbox -VBoxArgs @(
            "snapshot", $vmName, "take", "Clean-Baseline",
            "--description", "Clean miniSOC baseline before attack simulations"
        ) | Out-Null
        Write-Host "Snapshot 'Clean-Baseline' saved for '$vmName'." -ForegroundColor Green
    }
}

function Show-LabStatus {
    $vbox = Get-VBoxManagePath
    if (-not $vbox) {
        Write-Warning "VirtualBox is not installed."
        return
    }

    Write-Host "`n=== Registered VMs ===" -ForegroundColor Cyan
    Invoke-VBox -VBoxManage $vbox -VBoxArgs @("list", "vms") | ForEach-Object { Write-Host $_ }

    Write-Host "`n=== Running VMs ===" -ForegroundColor Cyan
    $running = Invoke-VBox -VBoxManage $vbox -VBoxArgs @("list", "runningvms")
    if ($running) {
        $running | ForEach-Object { Write-Host $_ -ForegroundColor Green }
    } else {
        Write-Host "(none running)"
    }

    Write-Host "`n=== Host-Only Networks ===" -ForegroundColor Cyan
    Get-HostOnlyInterfaces -VBoxManage $vbox | ForEach-Object {
        Write-Host ("{0} -> {1}/{2} ({3})" -f $_.Name, $_.IPAddress, $_.NetworkMask, $_.Status)
    }
}

switch ($Action) {
    "Check" {
        Invoke-HostCheck
    }
    "InstallPrereqs" {
        Install-Prerequisites
    }
    "SetupNetwork" {
        Setup-HostOnlyNetwork | Out-Null
    }
    "CreateUbuntuVM" {
        $adapter = Setup-HostOnlyNetwork
        New-WazuhUbuntuVM -HostOnlyAdapter $adapter
    }
    "CreateWindowsVM" {
        $adapter = Setup-HostOnlyNetwork
        New-WindowsVictimVM -HostOnlyAdapter $adapter
    }
    "TakeSnapshots" {
        New-CleanSnapshots
    }
    "Status" {
        Show-LabStatus
    }
    "All" {
        Invoke-HostCheck
        Install-Prerequisites
        $adapter = Setup-HostOnlyNetwork
        New-WazuhUbuntuVM -HostOnlyAdapter $adapter
        New-WindowsVictimVM -HostOnlyAdapter $adapter
    }
}
