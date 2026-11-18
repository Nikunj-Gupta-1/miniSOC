# miniSOC Workspace Instructions & Windows Handoff

## Project Overview
**miniSOC** is a beginner-friendly Security Operations Center (SOC) lab built with:
1. **Ubuntu Server 24.04 VM (`wazuh-server`)** running **Wazuh 4.14 All-in-One** (Manager + OpenSearch Indexer + Dashboard).
2. **Windows 10/11 Enterprise Evaluation VM (`win-eval-victim`)** running **Sysmon** + **Wazuh Agent**.
3. **Host AI Triage Helper** (`ai_helper/triage.py`) querying OpenSearch and summarizing alerts via OpenRouter (`openrouter/free` default).
4. **Incident Report** (`reports/INCIDENT_REPORT_TEMPLATE.md`).

## Mac-to-Windows Handoff Context
This repository was prepared for a direct handoff from macOS to the user's **Windows PC** running Antigravity locally.

If the user asks to **"set up the lab"**, **"continue from Mac"**, **"create the VMs"**, or **"run miniSOC"**:
1. Activate and follow the **`windows-lab-setup`** skill at `.agents/skills/windows-lab-setup/SKILL.md`.
2. Prefer running the turnkey automation scripts in `scripts/` rather than walking the user through manual VirtualBox clicks:
   - `scripts/setup_host_virtualbox.ps1` — host checks, winget prerequisite installs, VirtualBox Host-Only network (`192.168.56.0/24`), VM creation, and `Clean-Baseline` snapshots.
   - `scripts/setup_ubuntu_wazuh.sh` — Ubuntu Wazuh 4.14 All-in-One setup and `admin` password extraction.
   - `scripts/setup_windows_victim.ps1` — Windows Victim VM audit policies, Sysmon, Wazuh Agent, `ossec.conf`, and attack script staging.
3. Never commit `ai_helper/.env`, `ai_helper/.cache/`, or `ai_helper/output/` (these are gitignored).
4. Keep documentation comments/docstrings intact and verify `ai_helper` changes with `python -m unittest discover -s tests -v`.
