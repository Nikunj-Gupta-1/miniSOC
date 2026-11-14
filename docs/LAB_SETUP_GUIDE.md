# VirtualBox Lab Setup Guide (Windows/Linux PC)

Follow these steps in order on your Windows or Linux PC to build the 2-VM **miniSOC** lab without unnecessary complexity.

---

## Prerequisites

- **PC Specs:** 16 GB RAM minimum (32 GB ideal) and ~100 GB free disk space.
- **Software to Download:**
  1. [VirtualBox](https://www.virtualbox.org/)
  2. **Ubuntu Server 24.04 LTS** (or 22.04 LTS) ISO
  3. **Windows 10 or Windows 11 Evaluation** ISO/VM from Microsoft Evaluation Center
  4. [Sysinternals Sysmon](https://learn.microsoft.com/en-us/sysinternals/downloads/sysmon) (downloaded inside the Windows VM)

---

## Step 1: Set Up the VirtualBox Host-Only Network

1. Open VirtualBox -> **Tools** -> **Network** -> **Host-only Networks**.
2. Confirm a network exists (usually `VirtualBox Host-Only Ethernet Adapter`, subnet `192.168.56.0/24`, host IP `192.168.56.1`).
3. Leave DHCP enabled (or assign static IPs in Step 2 and Step 3 — static IPs are easiest).

---

## Step 2: Create VM #1 — The SOC Brain (Ubuntu + Wazuh All-in-One)

### 2.1 VM Settings
- **OS:** Ubuntu (64-bit)
- **RAM:** `8192 MB` (if your PC has 32 GB+ RAM) or `6144 MB` (if your PC has 16 GB RAM)
- **CPU:** `4 vCPUs`
- **Disk:** `50 GB` (dynamically allocated)
- **Network Adapter 1:** `NAT` (for internet downloads)
- **Network Adapter 2:** `Host-only Adapter`

### 2.2 Assign a Static Host-Only IP (Optional but Recommended)
After installing Ubuntu Server, check your two network interfaces:
```bash
ip a
```
Look for the second interface (often `enp0s8`) and give it `192.168.56.10/24` via Netplan (`/etc/netplan/01-netcfg.yaml`) or note whatever `192.168.56.x` IP DHCP gave it. We will refer to it as `<WAZUH_IP>` (`192.168.56.10`).

### 2.3 Install Wazuh 4.14 All-in-One (Wazuh Manager + OpenSearch + Dashboard)
Run these commands inside the Ubuntu VM:

```bash
sudo apt update && sudo apt upgrade -y
curl -sO https://packages.wazuh.com/4.14/wazuh-install.sh
```

- If your Ubuntu VM has **8 GB+ RAM**, run:
  ```bash
  sudo bash ./wazuh-install.sh -a
  ```
- If your Ubuntu VM has **6 GB RAM** (on a 16 GB host PC), add `-i` so the installer proceeds in lab mode:
  ```bash
  sudo bash ./wazuh-install.sh -a -i
  ```

At the end of the install, **write down the `admin` password** printed on screen! (You can also find it later inside `wazuh-install-files.tar` -> `wazuh-passwords.txt`.)

### 2.4 Verify the Dashboard From Your Host PC
1. On your **host PC browser**, go to: `https://192.168.56.10` (accept the self-signed lab certificate warning).
2. Sign in with username `admin` and the password from Step 2.3.
3. Optional check from inside Ubuntu VM to verify the OpenSearch Indexer API on port `9200`:
   ```bash
   curl -k -u admin:<ADMIN_PASSWORD> https://127.0.0.1:9200/_cat/nodes?v
   ```

---

## Step 3: Create VM #2 — The Victim (Windows Eval VM)

### 3.1 VM Settings
- **OS:** Windows 10/11 (64-bit)
- **RAM:** `4096 MB` (16 GB PC) or `6144 MB` (32 GB+ PC)
- **CPU:** `2 vCPUs`
- **Disk:** `40–50 GB`
- **Network Adapter 1:** `NAT`
- **Network Adapter 2:** `Host-only Adapter` (e.g., `192.168.56.20`)

### 3.2 Enable Windows Audit Logging (So Failed Logins Are Recorded)
Inside the Windows Eval VM, open **PowerShell as Administrator** and run:
```powershell
auditpol /set /subcategory:"Logon" /success:enable /failure:enable
auditpol /set /subcategory:"Account Management" /success:enable /failure:enable
auditpol /set /subcategory:"Scheduled Task" /success:enable /failure:enable
```
*(If a Windows localization uses slightly different subcategory names, `auditpol /get /category:*` lists the exact names on your VM.)*

### 3.3 Install Sysmon (Better Process & PowerShell Visibility)
1. Download **Sysmon** from Microsoft Sysinternals and a clean config (such as SwiftOnSecurity `sysmonconfig-export.xml` or the Wazuh community Sysmon config).
2. In **PowerShell as Administrator** inside the Sysmon folder:
   ```powershell
   .\Sysmon64.exe -accepteula -i sysmonconfig-export.xml
   ```

### 3.4 Install & Enroll the Wazuh Agent
1. In the **Wazuh Dashboard** on your browser -> **Agents** -> **Deploy new agent**.
2. Select **Windows**, enter your Wazuh Manager IP (`192.168.56.10`), and name the agent `win-eval-victim`.
3. Copy and run the generated PowerShell installer command inside **PowerShell as Administrator** on the Windows VM.
4. Add Sysmon log collection to `C:\Program Files (x86)\ossec-agent\ossec.conf` right before `</ossec_config>`:
   ```xml
   <localfile>
     <location>Microsoft-Windows-Sysmon/Operational</location>
     <log_format>eventchannel</log_format>
   </localfile>
   ```
5. Enable File Integrity Monitoring (FIM) on `C:\miniSOC_test` inside the `<syscheck>` section of `ossec.conf` (optional, helpful for the EICAR test):
   ```xml
   <directories check_all="yes" realtime="yes">C:\miniSOC_test</directories>
   ```
6. Restart the Wazuh service:
   ```powershell
   Restart-Service WazuhSvc
   ```
7. Refresh the Wazuh Dashboard and confirm `win-eval-victim` shows **Active**.

---

## Step 4: Take Clean VirtualBox Snapshots (Very Important!)

Before running any test attacks:
1. Shut down or pause both VMs cleanly (or snapshot live while idle).
2. In VirtualBox, click **Snapshots -> Take** on both VMs and name it **`Clean-Baseline`**.
3. Now you can run `scripts/simulate_attacks.ps1` as many times as you like, and restore `Clean-Baseline` in seconds before your live presentation!
