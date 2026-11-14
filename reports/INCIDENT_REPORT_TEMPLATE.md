# miniSOC Incident Investigation Report

- **Course:** AI in Cybersecurity
- **Student Name:** `<Your Name>`
- **Date:** `<YYYY-MM-DD>`
- **Environment:** VirtualBox Lab (`Ubuntu 24.04 Wazuh 4.14 All-in-One` + `Windows Evaluation VM`)

> **How to Use This Template (3 Easy Steps):**
> 1. Run all 4 scenarios from `scripts/simulate_attacks.ps1` and take 1 screenshot per alert in the Wazuh Dashboard.
> 2. Run `python ai_helper/triage.py --live` and open `ai_helper/output/triage_summary.md`.
> 3. Replace the `<...>` placeholders below with what **you** saw in your Dashboard (see the filled-in **Sample Example** first so you know what a finished section looks like).

---

## 1. Executive Summary

Briefly state in 3–4 plain sentences:
- What the miniSOC setup monitored (`win-eval-victim`).
- How many alerts were generated and investigated.
- Which simulated threats were confirmed, contained, and resolved.

---

## 2. Architecture & Data Flow Overview

- **Monitored Endpoint:** `win-eval-victim` (`<Windows VM 192.168.56.x IP>`) running Wazuh Agent + Sysmon
- **SIEM / SOC Brain:** `wazuh-server` (`<Ubuntu VM 192.168.56.x IP>`) running Wazuh Manager + OpenSearch Indexer + Dashboard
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

## Sample Reference Example (Delete Before Submitting)

<details>
<summary><strong>Click to see what one completed Incident section looks like</strong></summary>

### INC-001 (Sample): Repeated Failed Logon Attempts on `win-eval-victim`

- **Detection Timestamp (UTC):** `2026-11-14 14:05:01 - 14:05:03 UTC`
- **Affected Host & Account:** `win-eval-victim` / `miniSOC_fake_user`
- **Alert Source:** Windows Security Event Log (`Event ID 4625`)

#### A. What the AI Helper Flagged
- Flagged a burst of failed Windows authentication attempts against `miniSOC_fake_user` mapped to MITRE `T1110` (Brute Force).
- Suggested checking whether the target account actually exists, confirming the source IP, and checking whether any successful logon (`4624`) followed.

#### B. Manual Investigation Findings (Dashboard Evidence)
- **Raw Event ID / Rule:** Windows Event `4625`, Wazuh Rule `60122` (Level `10`).
- **Key Clues Observed:** Source `127.0.0.1` (`WIN-EVAL`), target user `miniSOC_fake_user`, no matching Event `4624` success afterward.
- **Screenshot Reference:** `[Insert Dashboard Screenshot #1 here]`

#### C. Timeline of Events
| Time | Event |
| :--- | :--- |
| `14:05:01` | Brute-force simulation began failing logins against `miniSOC_fake_user`. |
| `14:05:03` | Wazuh Rule `60122` fired in OpenSearch Dashboard after repeated failures. |
| `14:10:00` | Analyst verified logs, confirmed no successful breach (`4624`), and closed incident. |

#### D. Root Cause & Remediation Recommendations
- **Root Cause:** Controlled lab simulation testing failed authentication detection.
- **Real-World Containment & Fix:** Block offending IP if external, enforce Account Lockout Policy, require MFA/NLA on RDP, and verify no valid accounts were compromised.

</details>

---

## 4. Detailed Incident Investigations

*(Fill in INC-001 through INC-004 using your own Dashboard screenshots and observations.)*

### INC-001: `<Incident Title>`

- **Detection Timestamp (UTC):** `<timestamp>`
- **Affected Host & Account:** `<agent.name>` / `<target username>`
- **Alert Source:** `<Windows Security / Sysmon / Windows Defender>`

#### A. What the AI Helper Flagged
> Paste 2–3 key bullet points from `ai_helper/output/triage_summary.md` and note what you confirmed manually.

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
