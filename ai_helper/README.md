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

### 1. Preview Without Spending Anything (`--dry-run`)
```bash
python3 ai_helper/triage.py --file ai_helper/sample_alerts.json --dry-run
```

### 2. Configure Your OpenRouter Key
```bash
cp ai_helper/.env.example ai_helper/.env
# Edit ai_helper/.env and set OPENROUTER_API_KEY
```

### 3. Run Against Exported Alerts
```bash
python3 ai_helper/triage.py --file ai_helper/sample_alerts.json
```
The briefing is written to `ai_helper/output/triage_summary.md`.

### 4. Query OpenSearch Directly From the Lab
```bash
python3 ai_helper/triage.py --opensearch-url https://192.168.56.10:9200 --dry-run
python3 ai_helper/triage.py --opensearch-url https://192.168.56.10:9200
```
*(Set `OPENSEARCH_USER` and `OPENSEARCH_PASS` in `ai_helper/.env`.)*
