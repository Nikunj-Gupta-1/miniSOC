# AI Alert Explainer (`triage.py`)

`triage.py` reads Wazuh/OpenSearch alerts and uses **OpenRouter** to generate a plain-English triage briefing so you can investigate faster and prepare your Incident Report.

It uses **only Python's built-in standard library** (no `pip install` needed).

---

## Built-In OpenRouter Credit Protection

To keep usage near **\$0** out of your \$10 OpenRouter balance:

1. **Noise Filtering:** Ignores routine events below `--min-level 7`.
2. **Deduplication:** Collapses repeated alerts with the same `(rule.id, agent.name)` into one summary with an occurrence count.
3. **Payload Compaction:** Strips large raw logs and trims long strings before sending.
4. **Batch Cap:** Processes at most `--max-groups 5` unique alert groups per run.
5. **Free Default + Local Cache:** Defaults to `openrouter/free` and caches every AI reply locally in `ai_helper/.cache/` so re-running never charges twice.
6. **Zero-Spend Preview (`--dry-run`):** Inspects the compacted alerts and estimated tokens before sending any API call.

---

## Quick Usage

*(Use `python` on Windows or `python3` on Mac/Linux.)*

### 1. Preview Sample Alerts Without Spending Anything (`--dry-run`)
```bash
python ai_helper/triage.py --file ai_helper/sample_alerts.json --dry-run
```

### 2. Configure Your Keys (`ai_helper/.env`)
- **Windows:** `copy ai_helper\.env.example ai_helper\.env`
- **Mac / Linux:** `cp ai_helper/.env.example ai_helper/.env`

Edit `ai_helper/.env` in any text editor and set `OPENROUTER_API_KEY` (and `OPENSEARCH_URL` + `OPENSEARCH_PASS` when querying your Ubuntu VM live).

### 3. Run Against Your Live Lab (`--live`)
```bash
python ai_helper/triage.py --live --dry-run
python ai_helper/triage.py --live
```

### 4. Or Run Against an Exported JSON File (`--file`)
```bash
python ai_helper/triage.py --file ai_helper/sample_alerts.json
```

Read the generated plain-English briefing in **`ai_helper/output/triage_summary.md`**.
