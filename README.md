# miniSOC — Beginner-Friendly SOC Course Project

**miniSOC** is a simple, step-by-step Security Operations Center (SOC) lab built for an **AI in Cybersecurity** course.

![miniSOC — Architecture & Sample AI Triage Briefing Preview](assets/minisoc_overview.png)

```mermaid
flowchart LR
    A["1. Safe Attack Triggers\n(simulate_attacks.ps1)"] -->|"Simulates harmless threats"| B["2. Victim Machine\n(Windows Eval VM + Sysmon)"]
    B -->|"Windows & Sysmon logs"| C["3. SOC Brain\n(Ubuntu VM: Wazuh + OpenSearch)"]
    C -->|"Stores & displays alerts"| D["4. Security Dashboard\n(Web UI in Browser)"]
    C -->|"Exports Level >= 7 alerts"| E["5. AI Alert Helper\n(ai_helper/triage.py + OpenRouter)"]
    D -->|"Analyst verifies evidence"| F["6. Incident Report\n(INCIDENT_REPORT_TEMPLATE.md)"]
    E -->|"Plain-English triage summary"| F
```

You do **not** need prior networking or Linux experience. Follow the numbered steps below from top to bottom to:
1. Build two free virtual machines on your PC.
2. Generate 4 harmless, realistic security alerts.
3. View those alerts on a real security dashboard.
4. Use a small AI helper to explain the alerts in plain English.
5. Fill out your final Incident Report for class.

---

## Is Everything Free? (Yes!)

| Tool | Cost | What You Need to Know |
| :--- | :--- | :--- |
| **VirtualBox (Base Package)** | **Free** | Open-source (`GPLv3`). Download only the **Base Package** — **skip** the optional Extension Pack (you don't need it). |
| **Wazuh (Server, OpenSearch, Dashboard, Agent)** | **Free** | 100% open-source (`GPLv2` / `Apache 2.0`). No license key, no agent limit, no paid tier required. |
| **Ubuntu Server 24.04 LTS** | **Free** | Free Linux operating system for the SOC server VM. |
| **Windows 10/11 Evaluation VM** | **Free (90-Day Trial)** | Free official trial from Microsoft Evaluation Center — no product key needed for a course project. |
| **Sysinternals Sysmon** | **Free** | Official free Microsoft tool that gives clearer Windows security logs. |
| **OpenRouter AI Helper** | **Free default (`openrouter/free`)** | Defaults to `$0` free routing + `--dry-run` preview + local cache so your `$10` credits stay nearly untouched. |

---

## How It Works (In 5 Plain Sentences)

1. **Victim Computer (Windows VM):** Acts like a normal employee computer being watched by security sensors (**Sysmon** + **Wazuh Agent**).
2. **SOC Brain (Ubuntu VM):** Runs **Wazuh All-in-One** (which includes **Wazuh Manager**, the **OpenSearch** database, and the web **Dashboard**).
3. **Fire Drill (Safe Attack Script):** You run a harmless test script inside the Windows VM that mimics 4 real hacker actions without breaking anything.
4. **AI Assistant (`ai_helper/triage.py`):** Reads the high-priority alerts and writes a plain-English summary telling you what happened and what to check.
5. **You (The Analyst):** Open the web Dashboard, confirm the evidence with screenshots, and fill out the **Incident Report**.

Want the visual 1-page diagram? Read [ARCHITECTURE.md](ARCHITECTURE.md).

---

## Follow These 5 Steps From Start to Finish

### Step 1: Test the AI Helper Right Now on Sample Alerts (2 Minutes, `$0` Cost)
Before building any virtual machines, verify Python works on your computer using the built-in sample alerts:

**On Windows (PowerShell or Command Prompt):**
```powershell
python -m unittest discover -s tests -v
python ai_helper\triage.py --file ai_helper\sample_alerts.json --dry-run
```
*(If `python` isn't recognized on Windows, try `py` instead of `python`.)*

**On Mac / Linux:**
```bash
python3 -m unittest discover -s tests -v
python3 ai_helper/triage.py --file ai_helper/sample_alerts.json --dry-run
```

If you want to test a real OpenRouter response on the sample alerts:
- Copy `ai_helper\.env.example` to `ai_helper\.env` (on Mac/Linux: `cp ai_helper/.env.example ai_helper/.env`).
- Open `ai_helper/.env` in Notepad/TextEdit and paste your `OPENROUTER_API_KEY`.
- Run: `python ai_helper/triage.py --file ai_helper/sample_alerts.json`
- Open `ai_helper/output/triage_summary.md` to see the plain-English AI briefing.

### Step 2: Set Up VirtualBox, Wazuh, and the Windows VM
Follow the click-by-click beginner guide in **[docs/LAB_SETUP_GUIDE.md](docs/LAB_SETUP_GUIDE.md)** — or automate the host/VM provisioning with [scripts/setup_host_virtualbox.ps1](scripts/setup_host_virtualbox.ps1), [scripts/setup_ubuntu_wazuh.sh](scripts/setup_ubuntu_wazuh.sh), and [scripts/setup_windows_victim.ps1](scripts/setup_windows_victim.ps1) (see [AGENTS.md](AGENTS.md) if running via Antigravity on Windows).

### Step 3: Trigger Alerts & Take Dashboard Screenshots
Follow **[docs/ATTACK_PLAYBOOK.md](docs/ATTACK_PLAYBOOK.md)** to run the 4 harmless attack tests inside your Windows VM and view the results on the Wazuh Dashboard.

### Step 4: Run the AI Alert Helper on Your Live Lab Alerts
Run one command from your PC to fetch your live alerts directly from the Ubuntu VM (after setting `OPENSEARCH_URL` and `OPENSEARCH_PASS` in `ai_helper/.env`):
```bash
python ai_helper/triage.py --live --dry-run
python ai_helper/triage.py --live
```
*(Or export alerts to a JSON file and pass `--file alerts.json`.)*

### Step 5: Write & Present Your Incident Report
Open **[reports/INCIDENT_REPORT_TEMPLATE.md](reports/INCIDENT_REPORT_TEMPLATE.md)** — it includes a filled-in sample section (`INC-001` example) and clear placeholders so you can plug in your screenshots, AI notes, and verified clues in minutes.

---

## What Each File Is For

| File / Folder | Purpose |
| :--- | :--- |
| [ARCHITECTURE.md](ARCHITECTURE.md) | 1-page plain-English diagram and explanation of the SOC |
| [docs/LAB_SETUP_GUIDE.md](docs/LAB_SETUP_GUIDE.md) | Click-by-click VirtualBox + Ubuntu Wazuh + Windows VM setup |
| [docs/ATTACK_PLAYBOOK.md](docs/ATTACK_PLAYBOOK.md) | How to run the 4 safe tests, view results, and screenshot clues |
| [scripts/setup_host_virtualbox.ps1](scripts/setup_host_virtualbox.ps1) | Windows host script to install prereqs, setup VirtualBox networking, create VMs, and take snapshots |
| [scripts/setup_ubuntu_wazuh.sh](scripts/setup_ubuntu_wazuh.sh) | Automated Wazuh 4.14 All-in-One installer for the Ubuntu VM |
| [scripts/setup_windows_victim.ps1](scripts/setup_windows_victim.ps1) | Windows Victim VM script to enable audit logs, Sysmon, and Wazuh Agent |
| [scripts/simulate_attacks.ps1](scripts/simulate_attacks.ps1) | Harmless PowerShell test script with `-Cleanup` switch |
| [AGENTS.md](AGENTS.md) | Workspace instructions & Windows Antigravity handoff guide (with `.agents/skills/windows-lab-setup`) |
| [ai_helper/triage.py](ai_helper/triage.py) | Python AI Alert Explainer (OpenRouter + `--dry-run` + caching) |
| [ai_helper/sample_alerts.json](ai_helper/sample_alerts.json) | Built-in sample alerts for offline testing |
| [reports/INCIDENT_REPORT_TEMPLATE.md](reports/INCIDENT_REPORT_TEMPLATE.md) | Ready-to-fill Incident Report with an example walkthrough |
| [tests/test_triage.py](tests/test_triage.py) | Automated unit tests (`unittest`) |
