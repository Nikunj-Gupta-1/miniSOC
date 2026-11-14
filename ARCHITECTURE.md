# miniSOC Architecture Sheet (Simple Edition)

> **One-Sentence Summary:** **miniSOC** watches a Windows Evaluation VM for suspicious activity, raises security alerts in **Wazuh + OpenSearch**, uses a tiny **AI Alert Helper** to explain those alerts in plain English, and hands you clear evidence so you can investigate and write the **Incident Report**.

---

## 1. How the Pieces Fit Together

```mermaid
flowchart LR
    A["1. Safe Attack Triggers\n(Host PC / Windows Scripts)"] -->|"Simulates harmless threats"| B["2. Victim Machine\n(Windows Eval VM in VirtualBox)"]
    B -->|"Sends Windows & Sysmon logs"| C["3. SOC Brain\n(Ubuntu VM: Wazuh + OpenSearch)"]
    C -->|"Stores & displays alerts"| D["4. Security Dashboard\n(Web UI in Browser)"]
    C -->|"Exports high-priority alerts"| E["5. AI Alert Helper\n(Python Script + OpenRouter)"]
    D -->|"You inspect raw logs & timeline"| F["6. You: SOC Analyst\n(Verify Evidence & Write Incident Report)"]
    E -->|"Plain-English triage summary"| F
```

---

## 2. The 5 Building Blocks (In Plain Language)

| Component | What It Actually Is | Simple Analogy | Where It Runs |
| :--- | :--- | :--- | :--- |
| **1. Victim Machine** | Windows 10/11 Evaluation VM + **Wazuh Agent** + **Sysmon** | A house with door sensors and security cameras installed | VirtualBox VM #1 |
| **2. Safe Attack Triggers** | Small, harmless test scripts (`simulate_attacks.ps1`) | A planned fire drill to make sure the alarms actually ring | Inside the Windows VM |
| **3. SOC Brain** | **Wazuh All-in-One** on Ubuntu Server (includes **Wazuh Manager**, **OpenSearch database**, and **Wazuh Dashboard**) | The security control room that collects every log, checks rules, and sounds the alarm | VirtualBox VM #2 |
| **4. AI Alert Helper** | A small Python script (`ai_helper/triage.py`) using **OpenRouter** | A fast junior assistant who reads confusing alert codes and gives you a plain-English briefing | Your PC (or Ubuntu VM) |
| **5. Human Analyst (You)** | Your investigation + final presentation report | The lead investigator who checks the clues, confirms what really happened, and reports it | You! |

> **Why Wazuh All-in-One?** Beginners often think they need to install **Wazuh** and **ELK/OpenSearch** separately and wire them together. **Wazuh All-in-One already has OpenSearch built inside it** (the Wazuh Indexer *is* OpenSearch, and the Wazuh Dashboard *is* OpenSearch Dashboards). One install gives you both!

---

## 3. Step-by-Step Story of One Alert

1. **Trigger:** You run a safe test command that tries multiple wrong passwords on the Windows Eval VM (or writes the harmless EICAR test file).
2. **Capture:** Windows (and Sysmon) records the security event; the **Wazuh Agent** forwards that log to the **Wazuh Server** over the VirtualBox Host-Only network (`192.168.56.0/24`).
3. **Detection:** **Wazuh Manager** matches the log against built-in security rules (e.g., *"Multiple Windows logon failures"*) and saves the alert inside **OpenSearch**.
4. **Visualization:** You see the alert appear in the **Wazuh/OpenSearch Dashboard** in your web browser.
5. **AI Triage (Near \$0 Cost):** You run `ai_helper/triage.py`. It shrinks the messy alert JSON down to the key clues, skips low-level background noise, and asks **OpenRouter** (`openrouter/free` by default) for:
   - What happened in 2–3 simple sentences
   - Severity and MITRE ATT&CK tactic
   - What **you** should check next to confirm it
6. **Your Investigation & Report:** You inspect the raw log in the Dashboard, verify the user / command / file path, and complete [reports/INCIDENT_REPORT_TEMPLATE.md](reports/INCIDENT_REPORT_TEMPLATE.md).

---

## 4. The 4 Safe Demo Scenarios

| # | Scenario Name | Safe Trigger Used | What Wazuh Detects |
| :--- | :--- | :--- | :--- |
| **1** | **Password Brute-Force** | Repeated failed login attempts with a dummy username | Windows Event `4625` burst (Multiple authentication failures) |
| **2** | **Suspicious PowerShell** | Running a harmless Base64-encoded PowerShell echo command | Sysmon Process Creation + encoded PowerShell flags |
| **3** | **Harmless Malware Test** | Dropping the standard **EICAR** test string file (`eicar_test.txt`) | Windows Defender / File Integrity Monitoring alert |
| **4** | **Persistence Attempt** | Creating a temporary demo scheduled task `miniSOC_Demo_Task` | Windows Event `4698` / Sysmon process creation |

---

## 5. VirtualBox Network & RAM Budget (For Your Windows/Linux PC)

### Network Mode (Simple & Safe)
Give each VirtualBox VM **two network adapters**:
- **Adapter 1 — NAT:** Lets the VM reach the internet to download Wazuh, Sysmon, and updates.
- **Adapter 2 — Host-Only Adapter (`192.168.56.0/24`):** VirtualBox automatically assigns private lab IPs (e.g., `192.168.56.101` for Ubuntu Wazuh and `192.168.56.102` for Windows) so agent traffic stays isolated and your host browser opens `https://<WAZUH_IP>` directly with zero manual network configuration.

### RAM Budget Guide
Wazuh All-in-One (with OpenSearch) officially recommends **8 GB RAM / 4 vCPU**, though a test lab can run on 6 GB RAM using the `-i` installer flag.

| Your PC's Total RAM | Ubuntu Wazuh VM RAM | Windows Eval VM RAM | Left for Host OS |
| :--- | :--- | :--- | :--- |
| **16 GB PC** | 6 GB (install with `-a -i`) | 4 GB | ~6 GB |
| **32 GB+ PC** | 8 GB (standard `-a` install) | 6–8 GB | ~16 GB |

---

## 6. How AI Stays Simple, Honest, and Budget-Friendly

- **AI assists; it does NOT replace your investigation.** You still inspect the raw evidence in OpenSearch Dashboard and write the final Incident Report yourself.
- **Built-in OpenRouter Cost Controls:**
  1. Ignores routine noise below **Rule Level 7** (`--min-level 7`).
  2. **Deduplicates** repeated alerts (e.g., 8 failed logins become 1 grouped summary).
  3. Strips huge raw JSON down to essential fields before sending.
  4. Uses `openrouter/free` by default (with optional ultra-cheap fallback) and **caches** responses locally so re-running never charges twice.
  5. Includes `--dry-run` so you can verify payload size before spending a single cent.
