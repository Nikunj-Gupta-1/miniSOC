---
name: windows-lab-setup
description: >-
  Automated end-to-end Windows setup and execution runbook for the miniSOC
  VirtualBox lab (VirtualBox host provisioning, Ubuntu Wazuh All-in-One setup,
  Windows Victim VM setup, attack simulation, live AI triage, and incident
  report generation). Activate whenever the user asks to set up the lab,
  continue from the Mac handoff, create VMs, or run the miniSOC workflow.
---

# miniSOC Windows Automated Lab Setup Runbook

Follow these phases in order when setting up or resuming the **miniSOC** lab on a Windows PC.

## Phase 1: Host Check, Prerequisites & Network
1. Run the host readiness check first:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\setup_host_virtualbox.ps1 -Action Check
   ```
2. Verify RAM (~16 GB minimum, 32 GB+ ideal), free disk space (~100 GB recommended), and that hardware virtualization (`VT-x` / `AMD-V`) is enabled.
   - If virtualization is disabled in BIOS/UEFI, stop and instruct the user to enable it before creating VMs.
3. Install missing prerequisites (VirtualBox + Python 3) via `winget` if either was reported missing:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\setup_host_virtualbox.ps1 -Action InstallPrereqs
   ```
   *(If `VBoxManage` was freshly installed, start a fresh shell or call `"C:\Program Files\Oracle\VirtualBox\VBoxManage.exe"` explicitly.)*
4. Configure the VirtualBox Host-Only network (`192.168.56.0/24` with DHCP enabled):
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\setup_host_virtualbox.ps1 -Action SetupNetwork
   ```

## Phase 2: Locate ISOs & Create Both VMs
1. Search `$env:USERPROFILE\Downloads` (and common folders) for existing Ubuntu Server 24.04 (`*ubuntu*24.04*server*.iso`) and Windows 10/11 Evaluation (`*Win*Eval*.iso` or `*.iso`) files.
   - If either ISO is missing:
     - Ubuntu 24.04 Live Server ISO can be downloaded from `https://ubuntu.com/download/server` (or direct `ubuntu-24.04.x-live-server-amd64.iso` release mirror).
     - Windows 10/11 Enterprise Evaluation ISO must be downloaded by the user from Microsoft Evaluation Center (`https://www.microsoft.com/en-us/evalcenter/`).
2. Create the VMs (passing `-UnattendedUbuntu` if automating Ubuntu installation):
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\setup_host_virtualbox.ps1 `
     -Action CreateUbuntuVM `
     -UbuntuIsoPath "<PATH_TO_UBUNTU_ISO>" `
     -UnattendedUbuntu
   ```
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\setup_host_virtualbox.ps1 `
     -Action CreateWindowsVM `
     -WindowsIsoPath "<PATH_TO_WINDOWS_ISO>"
   ```
   *(If `-UnattendedUbuntu` is omitted and the user installs Ubuntu manually, remind them to check `[X] Install OpenSSH server` during setup.)*
3. Boot `wazuh-server` (and `win-eval-victim` when ready to run Windows Setup). Check status anytime with:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\setup_host_virtualbox.ps1 -Action Status
   ```

## Phase 3: Provision Ubuntu SOC Brain (`wazuh-server`) & Configure `ai_helper/.env`
1. Once Ubuntu finishes installing and boots, obtain its `192.168.56.x` Host-Only IP (or connect via NAT port-forward `ssh -p 2222 socadmin@127.0.0.1` and check `hostname -I`).
2. Stream `scripts/setup_ubuntu_wazuh.sh` over SSH to install Wazuh 4.14 All-in-One (Manager + OpenSearch + Dashboard) and extract the `admin` password:
   ```powershell
   Get-Content .\scripts\setup_ubuntu_wazuh.sh -Raw | ssh socadmin@<WAZUH_IP> "sudo bash -s"
   ```
   *(If passwordless sudo isn't enabled, copy the script with `scp scripts/setup_ubuntu_wazuh.sh socadmin@<WAZUH_IP>:/tmp/` and run `ssh -t socadmin@<WAZUH_IP> "sudo bash /tmp/setup_ubuntu_wazuh.sh"`.)*
3. Copy `ai_helper\.env.example` to `ai_helper\.env` if it does not exist, and populate:
   - `OPENSEARCH_URL=https://<WAZUH_IP>:9200`
   - `OPENSEARCH_USER=admin`
   - `OPENSEARCH_PASS=<extracted_admin_password>`
   - `OPENSEARCH_VERIFY_TLS=false`
   - Ask the user for `OPENROUTER_API_KEY` if not already set (do **not** commit `ai_helper/.env`).
4. Verify Dashboard access at `https://<WAZUH_IP>` in the browser.

## Phase 4: Provision Windows Victim VM (`win-eval-victim`) & Take Baseline Snapshots
1. After Windows Evaluation finishes installing inside `win-eval-victim`, open **PowerShell as Administrator** inside the Windows VM and run (either from a local copy or directly from GitHub):
   ```powershell
   Invoke-WebRequest -Uri "https://raw.githubusercontent.com/Nikunj-Gupta-1/miniSOC/main/scripts/setup_windows_victim.ps1" -OutFile "$env:TEMP\setup_windows_victim.ps1" -UseBasicParsing
   powershell -ExecutionPolicy Bypass -File "$env:TEMP\setup_windows_victim.ps1" -WazuhServerIP <WAZUH_IP>
   ```
2. Verify `win-eval-victim` shows a green **Active** badge in the Wazuh Dashboard (`https://<WAZUH_IP>`).
3. Save `Clean-Baseline` snapshots on both VMs from the Windows host:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\setup_host_virtualbox.ps1 -Action TakeSnapshots
   ```

## Phase 5: Run Attack Simulations, AI Triage & Incident Report
1. Inside Admin PowerShell on `win-eval-victim`, run the 4 harmless attack triggers:
   ```powershell
   powershell -ExecutionPolicy Bypass -File C:\miniSOC\simulate_attacks.ps1 -Scenario all -ConfirmLab
   ```
2. Wait 45–60 seconds for events to index into OpenSearch.
3. On the Windows host, test unit tests and run AI triage:
   ```powershell
   python -m unittest discover -s tests -v
   python ai_helper/triage.py --live --dry-run
   python ai_helper/triage.py --live
   ```
4. Inspect `ai_helper/output/triage_summary.md`, open `https://<WAZUH_IP>` to capture the 4 Dashboard evidence screenshots described in `docs/ATTACK_PLAYBOOK.md`, and help the user complete `reports/INCIDENT_REPORT_TEMPLATE.md`.
5. Remind the user to run cleanup inside `win-eval-victim` when done:
   ```powershell
   powershell -ExecutionPolicy Bypass -File C:\miniSOC\simulate_attacks.ps1 -Cleanup -ConfirmLab
   ```
