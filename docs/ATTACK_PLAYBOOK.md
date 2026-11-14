# miniSOC Safe Attack Playbook & Investigation Guide

This playbook explains how to trigger the **4 safe demo alerts** inside the Windows Eval VM and how to investigate each one in the Wazuh/OpenSearch Dashboard before writing your Incident Report.

---

## Step 1: Run the Safe Attack Script

Copy `scripts/simulate_attacks.ps1` into your Windows Eval VM (for example `C:\miniSOC\simulate_attacks.ps1`). Open **PowerShell as Administrator** and run:

```powershell
# Run all 4 safe scenarios
.\simulate_attacks.ps1 -Scenario all -ConfirmLab
```

Or run one scenario at a time:
```powershell
.\simulate_attacks.ps1 -Scenario bruteforce -ConfirmLab
.\simulate_attacks.ps1 -Scenario powershell -ConfirmLab
.\simulate_attacks.ps1 -Scenario eicar -ConfirmLab
.\simulate_attacks.ps1 -Scenario persistence -ConfirmLab
```

When finished testing, clean up the demo files and scheduled task:
```powershell
.\simulate_attacks.ps1 -Cleanup -ConfirmLab
```

---

## Step 2: What Each Scenario Triggers & How to Investigate

### Scenario 1: Password Brute-Force (`bruteforce`)
- **What the script does:** Attempts 8 failed logins against `127.0.0.1` using a non-existent dummy username `miniSOC_fake_user` (so real Windows accounts are never locked out).
- **What to look for in Dashboard:**
  - Windows Security **Event ID `4625`** (Failed Logon) and Wazuh aggregated rule (e.g., *Multiple Windows logon failures*).
- **Investigation clues to record:**
  - Target username (`miniSOC_fake_user`), source workstation/IP, failure count, and exact timestamp window.

### Scenario 2: Suspicious Encoded PowerShell (`powershell`)
- **What the script does:** Launches `powershell.exe -NoProfile -EncodedCommand ...` running a harmless `Write-Output` string.
- **What to look for in Dashboard:**
  - **Sysmon Event ID `1`** (Process Creation) or Windows PowerShell **Event ID `4104`** showing `-EncodedCommand`.
- **Investigation clues to record:**
  - Parent process (which launched PowerShell), full command line, decoded Base64 string (you can decode it safely during investigation!), and user context.

### Scenario 3: Harmless Malware Test (`eicar`)
- **What the script does:** Writes the industry-standard, 100% harmless **EICAR antivirus test string** to `C:\miniSOC_test\eicar_test.txt`.
- **What to look for in Dashboard:**
  - **Windows Defender** threat detection alert and/or **Wazuh Syscheck (FIM)** file creation/deletion alert.
- **Investigation clues to record:**
  - File path (`C:\miniSOC_test\eicar_test.txt`), threat name (`EICAR_Test_File`), whether Defender quarantined/blocked it automatically, and file hash if present.

### Scenario 4: Persistence via Scheduled Task (`persistence`)
- **What the script does:** Registers a harmless scheduled task named `miniSOC_Demo_Task` that only runs `cmd.exe /c echo miniSOC_demo_task`.
- **What to look for in Dashboard:**
  - Windows Security **Event ID `4698`** (A scheduled task was created) and/or Sysmon Process Creation for `schtasks.exe`.
- **Investigation clues to record:**
  - Task name (`\miniSOC_Demo_Task`), action command (`cmd.exe /c echo miniSOC_demo_task`), creator account, and whether persistence was cleaned up.

---

## Step 3: Export Alerts for the AI Alert Helper

You have two easy ways to feed alerts into `ai_helper/triage.py`:

### Option A: Export JSON From the Wazuh Dashboard (Simplest)
1. Open **Threat Hunting -> Events** (or **Discover** in OpenSearch Dashboards).
2. Filter to your time range (e.g., *Last 15 minutes*) and high severity (`rule.level >= 7`).
3. Export or copy the JSON hits to `alerts.json`, then run:
   ```bash
   python3 ai_helper/triage.py --file alerts.json --dry-run
   python3 ai_helper/triage.py --file alerts.json
   ```

### Option B: Query OpenSearch Directly Over Your Host-Only Network
```bash
python3 ai_helper/triage.py --opensearch-url https://192.168.56.10:9200 --dry-run
python3 ai_helper/triage.py --opensearch-url https://192.168.56.10:9200
```
*(Set `OPENSEARCH_USER=admin` and `OPENSEARCH_PASS=<your_password>` in `ai_helper/.env`.)*
