# miniSOC Incident Investigation Report

- **Course:** AI in Cybersecurity
- **Student Name:** `<Your Name>`
- **Date:** `<YYYY-MM-DD>`
- **Environment:** VirtualBox Lab (`Ubuntu 24.04 Wazuh 4.14 All-in-One` + `Windows Evaluation VM`)

---

## 1. Executive Summary

Briefly state in 3–4 plain sentences:
- What the miniSOC setup monitored (`win-eval-victim`).
- How many alerts were generated and investigated.
- Which simulated threats were confirmed, contained, and resolved.

---

## 2. Architecture & Data Flow Overview

- **Monitored Endpoint:** `win-eval-victim` (`192.168.56.20`) running Wazuh Agent + Sysmon
- **SIEM / SOC Brain:** `wazuh-server` (`192.168.56.10`) running Wazuh Manager + OpenSearch Indexer + Dashboard
- **AI Triage Helper:** `ai_helper/triage.py` (OpenRouter model: `<model_used>`) used strictly as a triage assistant; all evidence below was manually verified in the Dashboard.

---

## 3. Incident Summary Table

| Incident ID | Scenario | Wazuh Rule ID / Level | MITRE ATT&CK | Status |
| :--- | :--- | :--- | :--- | :--- |
| **INC-001** | Password Brute-Force Attempt | `<e.g., 60122 / Level 10>` | `T1110` (Credential Access) | Resolved (Lab Simulation) |
| **INC-002** | Suspicious Encoded PowerShell | `<e.g., 91817 / Level 12>` | `T1059.001` (Execution) | Resolved (Lab Simulation) |
| **INC-003** | Harmless EICAR Malware Test | `<e.g., 62123 / Level 12>` | `T1204` (Execution) | Quarantined / Cleaned |
| **INC-004** | Scheduled Task Persistence | `<e.g., 60115 / Level 9>` | `T1053.005` (Persistence) | Removed / Remediated |

---

## 4. Detailed Incident Investigations

*(Duplicate this block for each incident INC-001 through INC-004.)*

### INC-001: `<Incident Title>`

- **Detection Timestamp (UTC):** `<timestamp>`
- **Affected Host & Account:** `<agent.name>` / `<target username>`
- **Alert Source:** `<Windows Security / Sysmon / Windows Defender>`

#### A. What the AI Helper Flagged
> Paste 2–3 key bullet points from `ai_helper/output/triage_summary.md` and note what you confirmed or corrected manually.

#### B. Manual Investigation Findings (Dashboard Evidence)
- **Raw Event ID / Rule:** `<Event ID / Wazuh Rule ID>`
- **Key Clues Observed:** `<IP address, command line, file path, task name, etc.>`
- **Screenshot Reference:** `<Insert screenshot from Wazuh/OpenSearch Dashboard>`

#### C. Timeline of Events
| Time | Event |
| :--- | :--- |
| `<HH:MM:SS>` | `<Trigger / initial activity>` |
| `<HH:MM:SS>` | `<Wazuh alert generated in OpenSearch>` |
| `<HH:MM:SS>` | `<Analyst verified logs and applied cleanup/containment>` |

#### D. Root Cause & Remediation Recommendations
- **Root Cause:** `<Why the alert fired>`
- **Real-World Containment & Fix:** `<What a real SOC team would do, e.g., disable account, block IP, restrict PowerShell script signing, remove scheduled task>`

---

## 5. Reflection & Lessons Learned

- **Where AI Helped:** `<e.g., Quickly translated cryptic Windows Event IDs and Base64 flags into plain English>`
- **Where Human Verification Was Critical:** `<e.g., Checking parent processes, confirming whether the account existed, verifying real vs. test activity>`
- **Future Improvements:** `<e.g., Active response rules, additional endpoints, custom correlation rules>`
