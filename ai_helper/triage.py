#!/usr/bin/env python3
"""miniSOC AI Alert Explainer using OpenRouter with strict cost-saving guardrails."""

from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
import ssl
import sys
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Callable, Optional

OPENROUTER_CHAT_URL = "https://openrouter.ai/api/v1/chat/completions"
DEFAULT_MODEL = "openrouter/free"
DEFAULT_MIN_LEVEL = 7
DEFAULT_MAX_GROUPS = 5
DEFAULT_MAX_TOKENS = 450

BASE_DIR = Path(__file__).resolve().parent
DEFAULT_CACHE_DIR = BASE_DIR / ".cache"
DEFAULT_OUTPUT_PATH = BASE_DIR / "output" / "triage_summary.md"

# Table-driven mapping keeps compaction uniform and avoids repetitive branching.
FIELD_SPEC: list[tuple[str, tuple[str, ...], int]] = [
    ("timestamp", ("@timestamp", "timestamp"), 40),
    ("agent", ("agent.name",), 64),
    ("agent_ip", ("agent.ip",), 45),
    ("rule_id", ("rule.id",), 32),
    ("rule_level", ("rule.level",), 8),
    ("description", ("rule.description",), 180),
    ("mitre_id", ("rule.mitre.id",), 64),
    ("mitre_tactic", ("rule.mitre.tactic",), 64),
    ("event_id", ("data.win.system.eventID",), 16),
    ("channel", ("data.win.system.channel",), 80),
    (
        "user",
        (
            "data.win.eventdata.targetUserName",
            "data.win.eventdata.subjectUserName",
            "data.win.eventdata.user",
        ),
        80,
    ),
    ("src_ip", ("data.win.eventdata.ipAddress", "data.srcip"), 45),
    ("image", ("data.win.eventdata.image",), 140),
    ("parent_image", ("data.win.eventdata.parentImage",), 140),
    ("command_line", ("data.win.eventdata.commandLine",), 240),
    ("threat_name", ("data.win.eventdata.threatName",), 100),
    ("task_name", ("data.win.eventdata.taskName",), 100),
    ("file_path", ("data.win.eventdata.path", "syscheck.path"), 160),
]

SYSTEM_PROMPT = (
    "You are a helpful SOC Level-1 mentor assisting a cybersecurity student. "
    "Explain alerts in simple, clear language without jargon. Keep responses concise "
    "and always tell the student what concrete clues to verify manually in Wazuh/OpenSearch."
)


def load_dotenv(search_paths: Optional[list[Path]] = None) -> None:
    """Load key=value pairs from .env files into os.environ without overwriting existing vars."""
    candidates = search_paths or [BASE_DIR / ".env", Path.cwd() / ".env"]
    for env_path in candidates:
        if not env_path.is_file():
            continue
        for raw_line in env_path.read_text(encoding="utf-8").splitlines():
            line = raw_line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            key, value = line.split("=", 1)
            key = key.strip()
            value = value.strip().strip('"').strip("'")
            if key and key not in os.environ:
                os.environ[key] = value


def _nested_get(obj: dict[str, Any], dotted_path: str) -> Any:
    """Safely look up a dotted key path inside nested dictionaries."""
    cur: Any = obj
    for part in dotted_path.split("."):
        if not isinstance(cur, dict) or part not in cur:
            return None
        cur = cur[part]
    return cur


def _normalize_value(value: Any, max_len: int) -> Any:
    """Normalize scalars and lists into compact JSON-friendly values."""
    if value is None or value == "" or value == []:
        return None
    if isinstance(value, list):
        items = [str(item).strip() for item in value if str(item).strip()]
        joined = ", ".join(items)
        return joined[:max_len] + ("..." if len(joined) > max_len else "")
    if isinstance(value, (int, float, bool)):
        return value
    text = " ".join(str(value).split())
    if len(text) > max_len:
        return text[: max_len - 3] + "..."
    return text


def compact_alert(raw_alert: dict[str, Any]) -> dict[str, Any]:
    """Extract only essential security fields from a raw Wazuh/OpenSearch alert."""
    source = raw_alert.get("_source") if "_source" in raw_alert and isinstance(raw_alert["_source"], dict) else raw_alert
    compacted: dict[str, Any] = {}
    for out_key, paths, max_len in FIELD_SPEC:
        for path in paths:
            val = _nested_get(source, path)
            normalized = _normalize_value(val, max_len)
            if normalized is not None:
                compacted[out_key] = normalized
                break
    return compacted


def load_alerts_from_file(file_path: Path) -> list[dict[str, Any]]:
    """Load alerts from a JSON array, OpenSearch search response, single object, or NDJSON file."""
    text = file_path.read_text(encoding="utf-8").strip()
    if not text:
        raise ValueError(f"Alert file is empty: {file_path}")

    try:
        parsed = json.loads(text)
    except json.JSONDecodeError:
        # Fallback to NDJSON (one JSON object per line).
        records: list[dict[str, Any]] = []
        for idx, line in enumerate(text.splitlines(), start=1):
            stripped = line.strip()
            if not stripped:
                continue
            item = json.loads(stripped)
            if not isinstance(item, dict):
                raise ValueError(f"Line {idx} in {file_path} is not a JSON object.")
            records.append(item)
        if not records:
            raise ValueError(f"No valid alert objects found in {file_path}")
        return records

    if isinstance(parsed, list):
        return [item for item in parsed if isinstance(item, dict)]
    if isinstance(parsed, dict):
        hits = _nested_get(parsed, "hits.hits")
        if isinstance(hits, list):
            return [item for item in hits if isinstance(item, dict)]
        return [parsed]
    raise ValueError(f"Unsupported JSON structure in {file_path}")


def fetch_alerts_from_opensearch(
    base_url: str,
    username: str,
    password: str,
    min_level: int = DEFAULT_MIN_LEVEL,
    size: int = 100,
    verify_tls: bool = False,
) -> list[dict[str, Any]]:
    """Query recent alerts >= min_level from the Wazuh OpenSearch indexer."""
    endpoint = f"{base_url.rstrip('/')}/wazuh-alerts-*/_search"
    query = {
        "size": size,
        "sort": [{"@timestamp": {"order": "desc"}}],
        "query": {"range": {"rule.level": {"gte": min_level}}},
    }
    payload = json.dumps(query).encode("utf-8")
    token = base64.b64encode(f"{username}:{password}".encode("utf-8")).decode("ascii")
    req = urllib.request.Request(
        endpoint,
        data=payload,
        method="POST",
        headers={
            "Authorization": f"Basic {token}",
            "Content-Type": "application/json",
        },
    )
    # Lab Wazuh All-in-One uses self-signed certificates by default.
    context = ssl.create_default_context() if verify_tls else ssl._create_unverified_context()
    with urllib.request.urlopen(req, timeout=20, context=context) as resp:
        data = json.loads(resp.read().decode("utf-8"))
    hits = _nested_get(data, "hits.hits")
    return [item for item in hits if isinstance(item, dict)] if isinstance(hits, list) else []


def _parse_level(value: Any) -> int:
    """Convert rule.level into an integer safely."""
    try:
        return int(value)
    except (TypeError, ValueError):
        return 0


def group_alerts(
    raw_alerts: list[dict[str, Any]],
    min_level: int = DEFAULT_MIN_LEVEL,
    max_groups: int = DEFAULT_MAX_GROUPS,
) -> list[dict[str, Any]]:
    """Filter low-severity noise, deduplicate by (rule_id, agent), and sort by priority."""
    buckets: dict[tuple[str, str], dict[str, Any]] = {}

    for raw in raw_alerts:
        compact = compact_alert(raw)
        level = _parse_level(compact.get("rule_level"))
        if level < min_level:
            continue

        rule_id = str(compact.get("rule_id") or "unknown")
        agent = str(compact.get("agent") or "unknown")
        key = (rule_id, agent)

        if key not in buckets:
            buckets[key] = {
                "rule_id": rule_id,
                "rule_level": level,
                "agent": agent,
                "description": compact.get("description", "No rule description provided"),
                "occurrences": 0,
                "first_seen": compact.get("timestamp", ""),
                "last_seen": compact.get("timestamp", ""),
                "sample": compact,
            }

        bucket = buckets[key]
        bucket["occurrences"] += 1
        bucket["rule_level"] = max(bucket["rule_level"], level)
        ts = str(compact.get("timestamp") or "")
        if ts:
            if not bucket["first_seen"] or ts < bucket["first_seen"]:
                bucket["first_seen"] = ts
            if not bucket["last_seen"] or ts > bucket["last_seen"]:
                bucket["last_seen"] = ts

    ranked = sorted(
        buckets.values(),
        key=lambda item: (item["rule_level"], item["occurrences"]),
        reverse=True,
    )
    return ranked[:max_groups]


def build_prompt(group: dict[str, Any]) -> str:
    """Build a short, structured prompt for one deduplicated alert group."""
    payload = {
        "rule_id": group["rule_id"],
        "rule_level": group["rule_level"],
        "agent": group["agent"],
        "occurrences": group["occurrences"],
        "first_seen": group["first_seen"],
        "last_seen": group["last_seen"],
        "sample_alert": group["sample"],
    }
    compact_json = json.dumps(payload, separators=(",", ":"))
    return (
        "Analyze this deduplicated Wazuh alert group and answer concisely using these 4 headings:\n"
        "1. **What Happened (Plain English)** (2-3 simple sentences)\n"
        "2. **Severity & MITRE Context** (explain why this matters)\n"
        "3. **Next Investigation Steps** (3 concrete checks in Wazuh/OpenSearch Dashboard)\n"
        "4. **False-Positive Check** (what benign activity could look similar)\n\n"
        f"Alert data:\n{compact_json}"
    )


def estimate_tokens(text: str) -> int:
    """Roughly estimate token count (~4 characters per token) for dry-run budgeting."""
    return max(1, (len(text) + 3) // 4)


def call_openrouter(
    prompt: str,
    model: str,
    api_key: str,
    max_tokens: int = DEFAULT_MAX_TOKENS,
) -> tuple[str, dict[str, Any]]:
    """Send a single compact completion request to OpenRouter."""
    body = {
        "model": model,
        "temperature": 0.2,
        "max_tokens": max_tokens,
        "messages": [
            {"role": "system", "content": SYSTEM_PROMPT},
            {"role": "user", "content": prompt},
        ],
    }
    req = urllib.request.Request(
        OPENROUTER_CHAT_URL,
        data=json.dumps(body).encode("utf-8"),
        method="POST",
        headers={
            "Authorization": f"Bearer {api_key}",
            "Content-Type": "application/json",
            "X-Title": "miniSOC Alert Explainer",
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            data = json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as exc:
        err_body = exc.read().decode("utf-8", errors="replace")[:300]
        raise RuntimeError(
            f"OpenRouter HTTP {exc.code}: {err_body}. "
            "Tip: If using openrouter/free and rate-limited, wait a moment or set OPENROUTER_MODEL=openai/gpt-4o-mini."
        ) from exc

    choices = data.get("choices") or []
    if not choices or "message" not in choices[0]:
        raise RuntimeError(f"Unexpected OpenRouter response format: {json.dumps(data)[:300]}")
    content = str(choices[0]["message"].get("content", "")).strip()
    usage = data.get("usage") if isinstance(data.get("usage"), dict) else {}
    return content, usage


def analyze_group_with_cache(
    group: dict[str, Any],
    model: str,
    api_key: str,
    cache_dir: Path,
    use_cache: bool = True,
    max_tokens: int = DEFAULT_MAX_TOKENS,
    caller: Optional[Callable[[str, str, str, int], tuple[str, dict[str, Any]]]] = None,
) -> tuple[str, bool, dict[str, Any]]:
    """Return (explanation, cache_hit, usage_dict) using SHA-256 disk caching."""
    prompt = build_prompt(group)
    digest = hashlib.sha256(f"{model}\n{prompt}".encode("utf-8")).hexdigest()
    cache_file = cache_dir / f"{digest}.json"

    if use_cache and cache_file.is_file():
        cached = json.loads(cache_file.read_text(encoding="utf-8"))
        return str(cached["response"]), True, cached.get("usage", {})

    active_caller = caller or call_openrouter
    response, usage = active_caller(prompt, model, api_key, max_tokens)
    cache_dir.mkdir(parents=True, exist_ok=True)
    cache_file.write_text(
        json.dumps({"model": model, "response": response, "usage": usage}, indent=2),
        encoding="utf-8",
    )
    return response, False, usage


def render_markdown_report(
    results: list[dict[str, Any]],
    model: str,
    source_label: str,
    total_raw: int,
    min_level: int,
) -> str:
    """Format AI triage results into a clean analyst-ready Markdown briefing."""
    now = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M:%S UTC")
    lines = [
        "# miniSOC AI Alert Triage Briefing",
        "",
        f"- **Generated:** {now}",
        f"- **Source:** `{source_label}`",
        f"- **Model:** `{model}`",
        f"- **Alerts Scanned:** {total_raw} raw -> {len(results)} unique group(s) at rule level >= {min_level}",
        "",
        "> **Analyst Reminder:** Verify every clue in the Wazuh/OpenSearch Dashboard before writing your final Incident Report.",
        "",
        "---",
        "",
    ]

    for idx, item in enumerate(results, start=1):
        group = item["group"]
        cache_note = "cached ($0)" if item["cache_hit"] else "live API call"
        lines.extend(
            [
                f"## {idx}. Rule {group['rule_id']} (Level {group['rule_level']}) — {group['description']}",
                "",
                f"- **Agent:** `{group['agent']}`",
                f"- **Occurrences:** {group['occurrences']} ({group['first_seen']} to {group['last_seen']})",
                f"- **AI Lookup:** {cache_note}",
                "",
                item["explanation"],
                "",
                "---",
                "",
            ]
        )
    return "\n".join(lines)


def build_arg_parser() -> argparse.ArgumentParser:
    """Construct CLI argument parser."""
    parser = argparse.ArgumentParser(
        description="Explain compacted Wazuh/OpenSearch alerts using OpenRouter."
    )
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--file", type=Path, help="Path to exported Wazuh/OpenSearch JSON alerts.")
    source.add_argument("--live", action="store_true", help="Pull recent alerts using OPENSEARCH_URL from ai_helper/.env.")
    source.add_argument("--opensearch-url", help="OpenSearch base URL, e.g. https://192.168.56.10:9200")
    parser.add_argument("--min-level", type=int, default=DEFAULT_MIN_LEVEL, help="Minimum Wazuh rule level (default: 7).")
    parser.add_argument("--max-groups", type=int, default=DEFAULT_MAX_GROUPS, help="Max alert groups per run (default: 5).")
    parser.add_argument("--model", default=None, help="OpenRouter model override (default from OPENROUTER_MODEL or openrouter/free).")
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT_PATH, help="Markdown output path.")
    parser.add_argument("--cache-dir", type=Path, default=DEFAULT_CACHE_DIR, help="Directory for cached AI responses.")
    parser.add_argument("--no-cache", action="store_true", help="Ignore cached responses and force fresh API calls.")
    parser.add_argument("--dry-run", action="store_true", help="Preview compacted alerts and token estimate without calling OpenRouter.")
    return parser


def main(argv: Optional[list[str]] = None) -> int:
    """CLI entry point."""
    load_dotenv()
    args = build_arg_parser().parse_args(argv)

    model = args.model or os.environ.get("OPENROUTER_MODEL", DEFAULT_MODEL)

    if args.file:
        raw_alerts = load_alerts_from_file(args.file)
        source_label = str(args.file)
    else:
        opensearch_url = args.opensearch_url or os.environ.get("OPENSEARCH_URL", "").strip()
        if not opensearch_url:
            print(
                "Error: Set OPENSEARCH_URL in ai_helper/.env or pass --opensearch-url.",
                file=sys.stderr,
            )
            return 2
        os_user = os.environ.get("OPENSEARCH_USER", "admin")
        os_pass = os.environ.get("OPENSEARCH_PASS", "").strip()
        if not os_pass or os_pass == "replace-with-wazuh-admin-password":
            print(
                "Error: Set your real OPENSEARCH_PASS (Wazuh admin password) in ai_helper/.env.",
                file=sys.stderr,
            )
            return 2
        verify_tls = os.environ.get("OPENSEARCH_VERIFY_TLS", "false").lower() == "true"
        raw_alerts = fetch_alerts_from_opensearch(
            opensearch_url, os_user, os_pass, min_level=args.min_level, verify_tls=verify_tls
        )
        source_label = opensearch_url

    groups = group_alerts(raw_alerts, min_level=args.min_level, max_groups=args.max_groups)
    if not groups:
        print(f"No alerts found at rule level >= {args.min_level}.")
        return 0

    if args.dry_run:
        total_est = 0
        print(f"[DRY RUN] Model: {model} | Raw alerts: {len(raw_alerts)} | Grouped: {len(groups)}")
        for idx, group in enumerate(groups, start=1):
            prompt = build_prompt(group)
            est = estimate_tokens(SYSTEM_PROMPT + prompt)
            total_est += est
            print(
                f"  {idx}. Rule {group['rule_id']} (Level {group['rule_level']}, "
                f"x{group['occurrences']}) on {group['agent']} -> ~{est} input tokens"
            )
        print(f"[DRY RUN] Total estimated input tokens: ~{total_est} ($0.00 spent)")
        return 0

    api_key = os.environ.get("OPENROUTER_API_KEY", "").strip()
    if not api_key or api_key == "sk-or-v1-replace-me":
        print(
            "Error: Set a valid OPENROUTER_API_KEY in ai_helper/.env or environment.",
            file=sys.stderr,
        )
        return 2

    results: list[dict[str, Any]] = []
    cache_hits = 0
    for group in groups:
        explanation, cache_hit, usage = analyze_group_with_cache(
            group=group,
            model=model,
            api_key=api_key,
            cache_dir=args.cache_dir,
            use_cache=not args.no_cache,
        )
        if cache_hit:
            cache_hits += 1
        results.append({"group": group, "explanation": explanation, "cache_hit": cache_hit, "usage": usage})

    report = render_markdown_report(
        results=results,
        model=model,
        source_label=source_label,
        total_raw=len(raw_alerts),
        min_level=args.min_level,
    )
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(report, encoding="utf-8")
    print(
        f"Wrote triage briefing to {args.output} "
        f"({len(results)} group(s), {cache_hits} cache hit(s), model={model})."
    )
    for idx, item in enumerate(results, start=1):
        group = item["group"]
        print(
            f"  {idx}. Rule {group['rule_id']} (Level {group['rule_level']}, x{group['occurrences']}) "
            f"- {group['description']}"
        )
    print("Next step: Open the briefing above and copy verified clues into reports/INCIDENT_REPORT_TEMPLATE.md.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
