# Step-by-Step Guide: Trigger Alerts, View Results, and Run AI Triage

Once both VMs are running and `win-eval-victim` shows **Active** in the Wazuh Dashboard, follow these 4 simple parts.

---

## Part 1: Download & Run the Safe Attack Script (Inside Windows VM)

1. Inside the **Windows Eval VM**, open **PowerShell as Administrator** (Start -> type `powershell` -> right-click -> **Run as administrator**).
2. Download `simulate_attacks.ps1` straight into `C:\miniSOC`:
   ```powershell
   New-Item -ItemType Directory -Path C:\miniSOC -Force | Out-Null
   Invoke-WebRequest -Uri "https://raw.githubusercontent.com/Nikunj-Gupta-1/miniSOC/main/scripts/simulate_attacks.ps1" -OutFile "C:\miniSOC\simulate_attacks.ps1"
   cd C:\miniSOC
   ```
3. Run all 4 safe tests (using `-ExecutionPolicy Bypass` so Windows does not block local `.ps1` scripts):
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\simulate_attacks.ps1 -Scenario all -ConfirmLab
   ```
   *(Prefer one at a time? Replace `all` with `bruteforce`, `powershell`, `eicar`, or `persistence`.)*

4. **Wait 30–60 seconds** for the logs to reach Wazuh and OpenSearch.

---

## Part 2: View & Screenshot Results in the Wazuh Dashboard

Open your **main PC browser** at `https://<WAZUH_IP>` -> click **Threat Hunting** (or **Security Events**) -> click the **Events** tab -> set the time filter in the top-right to **Last 15 minutes**.

Take these **4 screenshots** for your presentation and Incident Report:

| Screenshot | What to Filter / Search in Dashboard | What It Proves |
| :--- | :--- | :--- |
| **1. Brute-Force Alert** | Filter `rule.level >= 7` or search `4625` / `miniSOC_fake_user` | Detects repeated failed logins (`Event ID 4625`) |
| **2. Encoded PowerShell Alert** | Search `EncodedCommand` or `powershell` | Sysmon / PowerShell catches obfuscated command execution (`Sysmon ID 1`) |
| **3. Malware Test Alert** | Search `EICAR` or `eicar_test.txt` | Defender / FIM catches the harmless EICAR test file |
| **4. Persistence Alert** | Search `miniSOC_Demo_Task` or `4698` | Security logs catch a suspicious newly created Scheduled Task (`Event ID 4698`) |

*(Tip: Click the `>` arrow next to any alert row in the Events table to expand and screenshot the full details like username, file path, and command line!)*

---

## Part 3: Run the AI Alert Explainer (On Your Main PC)

1. Open `miniSOC` on your main PC and copy `ai_helper/.env.example` to `ai_helper/.env`:
   - **Windows PowerShell / CMD:** `copy ai_helper\.env.example ai_helper\.env`
   - **Mac / Linux:** `cp ai_helper/.env.example ai_helper/.env`
2. Open `ai_helper/.env` and fill in:
   - `OPENROUTER_API_KEY` (your OpenRouter key)
   - `OPENSEARCH_URL=https://<WAZUH_IP>:9200` (e.g., `https://192.168.56.101:9200`)
   - `OPENSEARCH_PASS=<your Wazuh admin password>`
3. Preview first for **\$0**:
   ```bash
   python ai_helper/triage.py --live --dry-run
   ```
4. Generate the plain-English AI triage briefing:
   ```bash
   python ai_helper/triage.py --live
   ```
5. Open **`ai_helper/output/triage_summary.md`** to read the AI explanations and recommended verification checks.

*(Alternative: If you prefer exporting JSON from Dashboard -> Discover, save it as `alerts.json` and run `python ai_helper/triage.py --file alerts.json`.)*

---

## Part 4: Clean Up the Windows VM & Make Your Report

1. Inside Admin PowerShell on the **Windows Eval VM**, remove the temporary test file and scheduled task:
   ```powershell
   powershell -ExecutionPolicy Bypass -File C:\miniSOC\simulate_attacks.ps1 -Cleanup -ConfirmLab
   ```
2. Open **[reports/INCIDENT_REPORT_TEMPLATE.md](../reports/INCIDENT_REPORT_TEMPLATE.md)**, follow the filled-in sample (`INC-001` example), paste your screenshots + verified clues, and export to PDF/slides for your presentation!
