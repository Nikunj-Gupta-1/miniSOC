"""Unit tests for ai_helper/triage.py."""

import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "ai_helper"))

import triage  # noqa: E402


SAMPLE_ALERTS_PATH = REPO_ROOT / "ai_helper" / "sample_alerts.json"


class TestAlertLoadingAndGrouping(unittest.TestCase):
    def test_sample_alerts_filtering_and_deduplication(self) -> None:
        raw = triage.load_alerts_from_file(SAMPLE_ALERTS_PATH)
        # sample_alerts.json has 8 records: 2 low-level (levels 3, 5) + 3 repeated 60122 + 3 distinct high alerts
        self.assertEqual(len(raw), 8)

        groups = triage.group_alerts(raw, min_level=7, max_groups=5)
        self.assertEqual(len(groups), 4)

        by_rule = {g["rule_id"]: g for g in groups}
        self.assertNotIn("60106", by_rule)
        self.assertNotIn("550", by_rule)
        self.assertEqual(by_rule["60122"]["occurrences"], 3)
        self.assertEqual(by_rule["60122"]["first_seen"], "2026-11-14T14:05:01.000Z")
        self.assertEqual(by_rule["60122"]["last_seen"], "2026-11-14T14:05:03.000Z")

    def test_loads_opensearch_hits_and_ndjson_formats(self) -> None:
        sample = json.loads(SAMPLE_ALERTS_PATH.read_text(encoding="utf-8"))
        opensearch_payload = {"hits": {"hits": [{"_source": sample[2]}, {"_source": sample[5]}]}}
        ndjson_payload = "\n".join([json.dumps(sample[2]), json.dumps(sample[5])])

        with tempfile.TemporaryDirectory() as tmp:
            os_file = Path(tmp) / "opensearch.json"
            nd_file = Path(tmp) / "alerts.ndjson"
            os_file.write_text(json.dumps(opensearch_payload), encoding="utf-8")
            nd_file.write_text(ndjson_payload, encoding="utf-8")

            os_alerts = triage.load_alerts_from_file(os_file)
            nd_alerts = triage.load_alerts_from_file(nd_file)

        self.assertEqual(len(os_alerts), 2)
        self.assertEqual(len(nd_alerts), 2)
        self.assertEqual(triage.compact_alert(os_alerts[0])["rule_id"], "60122")

    def test_compaction_strips_bloat_and_truncates_long_commands(self) -> None:
        long_cmd = "powershell.exe " + ("A" * 400)
        alert = {
            "@timestamp": "2026-11-14T14:00:00Z",
            "full_log": "HUGE_RAW_BLOAT_IGNORED",
            "decoder": {"name": "sysmon"},
            "agent": {"name": "win-eval-victim"},
            "rule": {"id": "91817", "level": 12, "description": "Encoded PowerShell"},
            "data": {"win": {"eventdata": {"commandLine": long_cmd}}},
        }
        compact = triage.compact_alert(alert)
        self.assertNotIn("full_log", compact)
        self.assertNotIn("decoder", compact)
        self.assertLessEqual(len(compact["command_line"]), 240)
        self.assertTrue(compact["command_line"].endswith("..."))


class TestDryRunAndCaching(unittest.TestCase):
    def test_dry_run_makes_zero_network_calls(self) -> None:
        with mock.patch.object(triage, "call_openrouter") as mocked_api:
            exit_code = triage.main(["--file", str(SAMPLE_ALERTS_PATH), "--dry-run"])
        self.assertEqual(exit_code, 0)
        mocked_api.assert_not_called()

    def test_disk_cache_prevents_duplicate_openrouter_calls(self) -> None:
        raw = triage.load_alerts_from_file(SAMPLE_ALERTS_PATH)
        groups = triage.group_alerts(raw, min_level=7, max_groups=1)
        self.assertEqual(len(groups), 1)

        fake_caller = mock.Mock(return_value=("### Summary\nHarmless test.", {"total_tokens": 90}))

        with tempfile.TemporaryDirectory() as tmp:
            cache_dir = Path(tmp) / "cache"
            text1, hit1, _ = triage.analyze_group_with_cache(
                groups[0],
                model="openrouter/free",
                api_key="test-key",
                cache_dir=cache_dir,
                use_cache=True,
                caller=fake_caller,
            )
            text2, hit2, _ = triage.analyze_group_with_cache(
                groups[0],
                model="openrouter/free",
                api_key="test-key",
                cache_dir=cache_dir,
                use_cache=True,
                caller=fake_caller,
            )

        self.assertFalse(hit1)
        self.assertTrue(hit2)
        self.assertEqual(text1, text2)
        self.assertEqual(fake_caller.call_count, 1)

    def test_cli_generates_markdown_output_with_mocked_openrouter(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            out_path = Path(tmp) / "summary.md"
            cache_dir = Path(tmp) / "cache"
            with mock.patch.dict("os.environ", {"OPENROUTER_API_KEY": "sk-or-test-key"}), mock.patch.object(
                triage,
                "call_openrouter",
                return_value=("1. **What Happened**: Test alert explained.", {"total_tokens": 110}),
            ) as mocked_api:
                exit_code = triage.main(
                    [
                        "--file",
                        str(SAMPLE_ALERTS_PATH),
                        "--max-groups",
                        "2",
                        "--output",
                        str(out_path),
                        "--cache-dir",
                        str(cache_dir),
                    ]
                )

            self.assertEqual(exit_code, 0)
            self.assertEqual(mocked_api.call_count, 2)
            report = out_path.read_text(encoding="utf-8")
            self.assertIn("# miniSOC AI Alert Triage Briefing", report)
            self.assertIn("Rule 91817", report)
            self.assertIn("Rule 62123", report)
            self.assertIn("Test alert explained.", report)

    def test_dotenv_loading_respects_existing_env_vars(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            env_file = Path(tmp) / ".env"
            env_file.write_text(
                '# comment\nOPENROUTER_MODEL="openai/gpt-4o-mini"\nOPENROUTER_API_KEY=\'from-file\'\n',
                encoding="utf-8",
            )
            with mock.patch.dict("os.environ", {"OPENROUTER_API_KEY": "already-set"}, clear=True):
                triage.load_dotenv([env_file])
                self.assertEqual(triage.os.environ["OPENROUTER_API_KEY"], "already-set")
                self.assertEqual(triage.os.environ["OPENROUTER_MODEL"], "openai/gpt-4o-mini")

    def test_call_openrouter_parses_mocked_http_response(self) -> None:
        fake_payload = {
            "choices": [{"message": {"content": "Clear summary."}}],
            "usage": {"prompt_tokens": 50, "completion_tokens": 10},
        }
        fake_resp = mock.MagicMock()
        fake_resp.read.return_value = json.dumps(fake_payload).encode("utf-8")
        fake_resp.__enter__.return_value = fake_resp

        with mock.patch.object(triage.urllib.request, "urlopen", return_value=fake_resp) as mocked_open:
            content, usage = triage.call_openrouter("prompt", "openrouter/free", "sk-test", 300)

        self.assertEqual(content, "Clear summary.")
        self.assertEqual(usage["prompt_tokens"], 50)
        sent_req = mocked_open.call_args[0][0]
        self.assertEqual(sent_req.full_url, triage.OPENROUTER_CHAT_URL)
        self.assertEqual(sent_req.get_header("Authorization"), "Bearer sk-test")

    def test_fetch_alerts_from_opensearch_uses_basic_auth_and_parses_hits(self) -> None:
        fake_hits = {"hits": {"hits": [{"_source": {"rule": {"id": "60122", "level": 10}}}]}}
        fake_resp = mock.MagicMock()
        fake_resp.read.return_value = json.dumps(fake_hits).encode("utf-8")
        fake_resp.__enter__.return_value = fake_resp

        with mock.patch.object(triage.urllib.request, "urlopen", return_value=fake_resp) as mocked_open:
            hits = triage.fetch_alerts_from_opensearch(
                "https://192.168.56.10:9200/",
                "admin",
                "secret-pass",
                min_level=7,
                verify_tls=False,
            )

        self.assertEqual(len(hits), 1)
        sent_req = mocked_open.call_args[0][0]
        self.assertEqual(sent_req.full_url, "https://192.168.56.10:9200/wazuh-alerts-*/_search")
        self.assertTrue(sent_req.get_header("Authorization").startswith("Basic "))

    def test_live_flag_reads_opensearch_url_from_env_for_dry_run(self) -> None:
        sample = json.loads(SAMPLE_ALERTS_PATH.read_text(encoding="utf-8"))
        with mock.patch.dict(
            "os.environ",
            {"OPENSEARCH_URL": "https://192.168.56.101:9200", "OPENSEARCH_PASS": "lab-pass"},
            clear=True,
        ), mock.patch.object(
            triage, "fetch_alerts_from_opensearch", return_value=[sample[5]]
        ) as mocked_fetch:
            exit_code = triage.main(["--live", "--dry-run"])

        self.assertEqual(exit_code, 0)
        mocked_fetch.assert_called_once_with(
            "https://192.168.56.101:9200",
            "admin",
            "lab-pass",
            min_level=triage.DEFAULT_MIN_LEVEL,
            verify_tls=False,
        )


if __name__ == "__main__":
    unittest.main()
