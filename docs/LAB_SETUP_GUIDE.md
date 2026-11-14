# Step-by-Step VirtualBox Setup Guide (No Experience Needed)

This guide walks you through **every single click** on your Windows (or Linux) PC to set up your two free virtual machines (VMs) inside VirtualBox.

> **Important Licensing Note:** Download only the **VirtualBox Base Package** (100% free & open-source). You do **not** need the optional VirtualBox Extension Pack. Wazuh, Ubuntu, and Sysmon are also 100% free, and Windows Evaluation gives a free 90-day trial.

---

## Step 0: Quick 2-Minute PC Check (Do This First!)

1. **Check your RAM (on Windows):**
   - Press `Ctrl + Shift + Esc` to open **Task Manager**.
   - Click **Performance** -> **Memory**.
   - Look at the number in the top-right: you need **16 GB** (minimum) or **32 GB+** (ideal), plus **~100 GB free disk space**.
2. **Check Virtualization is turned on (prevents VirtualBox errors):**
   - Still in Task Manager -> **Performance** -> **CPU**.
   - Look near the bottom-right for **Virtualization: Enabled**.
   - *(If it says Disabled, restart your PC, enter BIOS/UEFI with `F2`/`F10`/`Del`, and enable "Intel VT-x" or "AMD-V / SVM".)*

### Download These 4 Free Files on Your PC
1. **VirtualBox Base Package:** https://www.virtualbox.org/wiki/Downloads (click **Windows hosts** or **Linux distributions**; install with all default Next -> Next -> Finish choices).
2. **Ubuntu Server 24.04 LTS ISO:** https://ubuntu.com/download/server (the big green Download button).
3. **Windows 10 or 11 Enterprise Evaluation ISO:** Search Microsoft Evaluation Center for "Windows 11 Enterprise Evaluation" (or Windows 10 Enterprise Evaluation) -> download the **64-bit ISO**.
4. **Python 3 (if not installed on your PC yet):** https://www.python.org/downloads/ (during Windows install, check the box **"Add python.exe to PATH"**).

---

## Step 1: Make Sure VirtualBox Has a Private Lab Network

1. Open **VirtualBox**.
2. Click **File** -> **Tools** -> **Network Manager** (or click the **Tools** icon -> **Network**).
3. Click the **Host-only Networks** tab.
4. Make sure at least one entry exists (usually `VirtualBox Host-Only Ethernet Adapter` with IPv4 `192.168.56.1/24`).
   - If the list is empty, click **Create**.
   - Make sure **DHCP Server** is checked/enabled (so VirtualBox automatically hands out `192.168.56.x` IP addresses with zero manual config!).

---

## Step 2: Create VM #1 — The SOC Brain (Ubuntu + Wazuh)

### 2.1 Create the Virtual Machine
1. In VirtualBox, click **New**.
2. Fill in:
   - **Name:** `wazuh-server`
   - **ISO Image:** Browse and pick the `ubuntu-24.04...-live-server-amd64.iso` you downloaded.
   - **IMPORTANT:** Check the box **"Skip Unattended Installation"** -> click **Next**.
3. Hardware screen:
   - **Base Memory (RAM):** Set to **`6144 MB`** (if your PC has 16 GB RAM) or **`8192 MB`** (if your PC has 32 GB+ RAM).
   - **Processors:** Set to **`4 CPUs`** -> click **Next**.
4. Virtual Hard Disk screen:
   - Set disk size to **`50 GB`** -> click **Next** -> **Finish**.

### 2.2 Add the Second Network Adapter (So Your PC Can Reach It)
1. Click `wazuh-server` -> click **Settings** -> **Network**.
2. **Adapter 1:** Leave as **Attached to: NAT** (this gives Ubuntu internet access).
3. Click the **Adapter 2** tab -> check **Enable Network Adapter** -> set **Attached to:** **`Host-only Adapter`** -> click **OK**.

### 2.3 Install Ubuntu Server (Just Press Enter Except One Checkbox!)
1. Select `wazuh-server` and click **Start**.
2. When the black menu appears, press `Enter` on **Try or Install Ubuntu Server**.
3. Keep pressing `Enter` on the blue screens (Language, Keyboard, Network, Proxy, Mirror, Storage — default "Use an entire disk" is fine, confirm **Continue**).
4. **Profile setup:** Enter a simple name, server name (`wazuh-server`), username (e.g., `socadmin`), and an easy lab password -> **Done**.
5. **IMPORTANT — SSH Setup Screen:** Press **Spacebar** on **`[ ] Install OpenSSH server`** so it shows **`[X] Install OpenSSH server`**, then select **Done**.
   *(Why? This lets you run commands from your normal PC terminal where copy-paste works easily!)*
6. Skip "Featured Server Snaps" (**Done**) and wait ~5–10 minutes until **Reboot Now** appears -> press `Enter` (if it says "Please remove installation medium", press `Enter`).

### 2.4 Find Your Ubuntu IP Address
Log into the Ubuntu black screen with `socadmin` and your password, then type:
```bash
hostname -I
```
Look for the IP starting with **`192.168.56.`** (for example `192.168.56.101`). Write it down — this is your **`<WAZUH_IP>`**!

### 2.5 Connect via Copy-Paste & Install Wazuh (1 Command!)
On your **main Windows PC**, open **PowerShell** (Start -> type `powershell` -> Enter) and connect to Ubuntu:
```powershell
ssh socadmin@192.168.56.101
```
*(Replace `192.168.56.101` with your `<WAZUH_IP>`, type `yes`, and enter your password.)*

Now paste these commands to install **Wazuh 4.14 All-in-One** (includes Wazuh Manager + OpenSearch + Dashboard):
```bash
sudo apt update && sudo apt upgrade -y
curl -sO https://packages.wazuh.com/4.14/wazuh-install.sh
```

- If your Ubuntu VM has **8 GB RAM**, run:
  ```bash
  sudo bash ./wazuh-install.sh -a
  ```
- If your Ubuntu VM has **6 GB RAM** (on a 16 GB PC), run with `-i`:
  ```bash
  sudo bash ./wazuh-install.sh -a -i
  ```

Wait ~5–10 minutes. At the end, it prints your **`admin` password** — **copy and save it!**
*(Lost it? Run `sudo tar -O -xf wazuh-install-files.tar wazuh-installation-assistant/wazuh-passwords.txt` or `sudo tar -tf wazuh-install-files.tar` to locate `wazuh-passwords.txt`.)*

### 2.6 Open the Dashboard in Your Browser
1. On your **main PC**, open Chrome/Edge and go to: `https://<WAZUH_IP>` (e.g., `https://192.168.56.101`).
2. You will see a "Your connection is not private" warning (normal for a local lab). Click **Advanced -> Proceed**.
3. Log in with username **`admin`** and the password you saved!

---

## Step 3: Create VM #2 — The Victim (Windows Eval VM)

### 3.1 Create the VM
1. In VirtualBox, click **New**.
   - **Name:** `win-eval-victim`
   - **ISO Image:** Browse and pick your Windows 10/11 Enterprise Evaluation ISO.
   - Check **"Skip Unattended Installation"** -> **Next**.
2. Hardware:
   - **RAM:** `4096 MB` (16 GB PC) or `6144 MB` (32 GB+ PC)
   - **CPUs:** `2`
   - **Disk:** `50 GB` -> **Finish**.
3. **Settings -> Network**:
   - **Adapter 1:** `NAT`
   - **Adapter 2:** Enable -> **`Host-only Adapter`** -> **OK**.
4. Start the VM and install Windows normally (choose **"I don't have a product key"** if asked, **"Custom: Install Windows only"**, and create an easy local account like `Student`).
5. Turn on copy-paste into the Windows VM: in the VirtualBox top bar of the running VM, click **Devices -> Shared Clipboard -> Bidirectional** (and optionally **Devices -> Insert Guest Additions CD image** if needed).

### 3.2 Open PowerShell as Administrator (Inside Windows VM)
Click the Windows Start button -> type **`powershell`** -> right-click **Windows PowerShell** -> click **Run as administrator** -> click **Yes**.

### 3.3 Turn On Windows Audit Logging
Copy and paste these 3 lines into that Admin PowerShell window:
```powershell
auditpol /set /subcategory:"Logon" /success:enable /failure:enable
auditpol /set /subcategory:"Account Management" /success:enable /failure:enable
auditpol /set /subcategory:"Scheduled Task" /success:enable /failure:enable
```

### 3.4 Install Sysmon (Copy-Paste One-Liner)
Still in Admin PowerShell inside the Windows VM, run these lines to download Microsoft Sysmon + SwiftOnSecurity's standard config and install it automatically:
```powershell
New-Item -ItemType Directory -Path C:\Sysmon -Force | Out-Null
Invoke-WebRequest -Uri "https://download.sysinternals.com/files/Sysmon.zip" -OutFile "C:\Sysmon\Sysmon.zip"
Expand-Archive -Path "C:\Sysmon\Sysmon.zip" -DestinationPath "C:\Sysmon" -Force
Invoke-WebRequest -Uri "https://raw.githubusercontent.com/SwiftOnSecurity/sysmon-config/master/sysmonconfig-export.xml" -OutFile "C:\Sysmon\sysmonconfig-export.xml"
C:\Sysmon\Sysmon64.exe -accepteula -i C:\Sysmon\sysmonconfig-export.xml
```

### 3.5 Connect Windows VM to Wazuh
1. On your **main PC browser** inside the Wazuh Dashboard -> click **Agents** (or **Agents management -> Summary**) -> **Deploy new agent**.
2. Choose **Windows (MSI)**, enter your **`<WAZUH_IP>`** (e.g., `192.168.56.101`) as the Server Address, name it **`win-eval-victim`**, and copy the generated PowerShell command.
3. Paste and run that command inside **Admin PowerShell on the Windows VM**.
4. Tell the Wazuh Agent to also collect **Sysmon** and watch `C:\miniSOC_test` by running this safe helper in **Admin PowerShell on the Windows VM**:
   ```powershell
   $confPath = "C:\Program Files (x86)\ossec-agent\ossec.conf"
   $xml = Get-Content $confPath -Raw
   $insert = @"
     <localfile>
       <location>Microsoft-Windows-Sysmon/Operational</location>
       <log_format>eventchannel</log_format>
     </localfile>
     <syscheck>
       <directories check_all="yes" realtime="yes">C:\miniSOC_test</directories>
     </syscheck>
   </ossec_config>
   "@
   $xml -replace '</ossec_config>', $insert | Set-Content $confPath -Encoding UTF8
   Restart-Service WazuhSvc
   ```
5. Refresh the Wazuh Dashboard in your browser — **`win-eval-victim`** should show a green **Active** badge within 30 seconds!

---

## Step 4: Save a Clean Snapshot (Undo Button!)

1. In VirtualBox, select `wazuh-server` -> **Snapshots** (top-right menu icon on the VM) -> **Take** -> name it `Clean-Baseline`.
2. Repeat for `win-eval-victim` -> **Take** -> name it `Clean-Baseline`.
3. Whenever you want a fresh reset before presenting, right-click `Clean-Baseline` -> **Restore**.

---

## Quick Troubleshooting (Most Common Beginner Snags)

| Problem | Quick Fix |
| :--- | :--- |
| **"64-bit Ubuntu" missing in VirtualBox** | Virtualization is off in BIOS/UEFI (see Step 0). Enable Intel VT-x / AMD-V in BIOS. |
| **Browser blocks `https://<WAZUH_IP>`** | Click **Advanced -> Proceed anyway**. It is only warning because the lab uses a self-signed certificate. |
| **Agent says `Never connected`** | Verify `<WAZUH_IP>` matches `hostname -I` (`192.168.56.x`), and test `Test-NetConnection <WAZUH_IP> -Port 1514` from Windows VM PowerShell. |
| **"Running scripts is disabled"** | Always run PowerShell scripts with `powershell -ExecutionPolicy Bypass -File .\simulate_attacks.ps1 ...` (see Attack Playbook). |
| **Ubuntu SSH times out** | Check **Adapter 2** is **Host-only Adapter** on `wazuh-server` and re-check `hostname -I`. |
