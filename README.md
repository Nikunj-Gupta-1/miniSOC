# miniSOC — Solo Course Project Starter Kit

**miniSOC** is a lightweight, easy-to-understand Security Operations Center (SOC) lab built for an **AI in Cybersecurity** course.

It monitors a **Windows Evaluation VM**, generates realistic security alerts in **Wazuh + OpenSearch**, uses a low-cost **OpenRouter AI Alert Explainer** to translate alert noise into plain-English triage guidance, and gives you a structured template to present your **Incident Report**.

---

## How It Works (At a Glance)

1. **Victim Machine (Windows Eval VM in VirtualBox):** Runs normal Windows services, Sysmon, and the **Wazuh Agent**.
2. **SOC Brain (Ubuntu VM in VirtualBox):** Runs **Wazuh All-in-One** (Wazuh Manager + OpenSearch Indexer + Wazuh Dashboard).
3. **Safe Attack Triggers:** Harmless, reversible PowerShell tests trigger 4 realistic alert scenarios.
4. **AI Alert Helper (`ai_helper/triage.py`):** Compacts high-severity alerts, deduplicates repeats, and asks OpenRouter (`openrouter/free` by default) for a plain-English triage briefing while protecting your API credits.
5. **Human Analyst (You):** Verifies raw logs in the Dashboard and presents the final **Incident Report**.

---

## Project Folder Map

| File / Folder | Purpose |
| :--- | :--- |
| [ARCHITECTURE.md](ARCHITECTURE.md) | Simple, plain-English SOC architecture sheet & diagram |
| [docs/LAB_SETUP_GUIDE.md](docs/LAB_SETUP_GUIDE.md) | Step-by-step VirtualBox + Wazuh + Windows Eval VM setup |
| [docs/ATTACK_PLAYBOOK.md](docs/ATTACK_PLAYBOOK.md) | What the 4 safe attacks do & how to investigate them |
| [scripts/simulate_attacks.ps1](scripts/simulate_attacks.ps1) | Safe, reversible PowerShell script to trigger alerts in the Windows VM |
| [ai_helper/triage.py](ai_helper/triage.py) | Zero-dependency Python AI Alert Explainer (OpenRouter + caching) |
| [ai_helper/sample_alerts.json](ai_helper/sample_alerts.json) | Sample Wazuh alerts so you can test `triage.py` right away |
| [reports/INCIDENT_REPORT_TEMPLATE.md](reports/INCIDENT_REPORT_TEMPLATE.md) | Ready-to-fill Incident Report template for your presentation |
| [tests/test_triage.py](tests/test_triage.py) | Automated unit tests for the AI Alert Explainer |

---

## Quick Start (Test the AI Helper Right Now — \$0 Cost)

You can test the Python AI Alert Explainer immediately on your Mac or PC before building the VMs:

```bash
# 1. Run automated tests
python3 -m unittest discover -s tests -v

# 2. Preview compacted alerts and token estimate (spends $0)
python3 ai_helper/triage.py --file ai_helper/sample_alerts.json --dry-run
```

To run with your OpenRouter key:

```bash
cp ai_helper/.env.example ai_helper/.env
# Add your OPENROUTER_API_KEY inside ai_helper/.env
python3 ai_helper/triage.py --file ai_helper/sample_alerts.json
```

Next, copy this folder onto your Windows/Linux PC and follow [docs/LAB_SETUP_GUIDE.md](docs/LAB_SETUP_GUIDE.md) to set up your 2-VM VirtualBox lab.
