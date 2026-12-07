import importlib.util
from pathlib import Path
import tempfile
import unittest

spec = importlib.util.spec_from_file_location("probe", Path(__file__).with_name("probe.py"))
probe = importlib.util.module_from_spec(spec)
spec.loader.exec_module(probe)


class ProbeTests(unittest.TestCase):
    def test_disconnected_never_matches_connected(self):
        sync = probe.parse_sync("Workspace: DISCONNECTED · acked 2s ago · drops 1")
        self.assertEqual(sync["state"], "disconnected")
        self.assertEqual(probe.classify(sync, None, 100, {})[0], "danger")

    def test_green_requires_fresh_ack(self):
        for value in (None, 61):
            self.assertEqual(probe.classify({"state": "connected", "ack_age": value}, None, 100, {})[0], "warning")
        self.assertEqual(probe.classify({"state": "unknown"}, None, 100, {})[0], "neutral")
        self.assertEqual(probe.classify({"state": "connected", "ack_age": 5}, None, 100, {})[0], "success")

    def test_recovery_not_immediately_green(self):
        sync = {"state": "connected", "ack_age": 2, "drops": 4}
        self.assertEqual(probe.classify(sync, None, 100, {"drops": 3})[:2],
                         ("warning", "Синхронизация восстановилась после обрыва"))

    def test_event_is_not_claimed_as_current_connection_state(self):
        sync = {"state": "connected", "ack_age": 2}
        event = {"at": 100}
        self.assertEqual(probe.classify(sync, event, 120, {})[0], "warning")
        self.assertEqual(probe.classify(sync, event, 300, {})[0], "success")
        event["at"] = 400
        self.assertEqual(probe.classify(sync, event, 300, {})[0], "success")

    def test_only_network_harness_events_and_no_raw_text(self):
        raw = "2026-11-15T22:03:53.598290Z  INFO zeron_harness::codex: codex retrying: stream disconnected: Broken pipe SECRET"
        now = 1794780250
        # Use the actual timestamp as the clock rather than relying on the fixture date.
        now = int(probe.dt.datetime.fromisoformat("2026-11-15T22:04:00+00:00").timestamp())
        event = probe.provider_event(raw, now)
        self.assertEqual(event["provider"], "Codex")
        self.assertTrue(event["retry"])
        self.assertNotIn("SECRET", str(event))
        self.assertIsNone(probe.provider_event(raw.replace("zeron_harness::codex", "zeron_rpc::server"), now))
        self.assertIsNone(probe.provider_event(raw.replace("stream disconnected: Broken pipe SECRET", "context compacted"), now))
        self.assertIsNone(probe.provider_event(raw, now - 100))

    def test_incremental_rotation_and_partial_lines(self):
        now = int(probe.dt.datetime.fromisoformat("2026-11-15T22:04:00+00:00").timestamp())
        line = b"2026-11-15T22:03:53Z  INFO zeron_harness::codex: codex retrying: Broken pipe\n"
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "engine.log"
            path.write_bytes(line[:-5])
            cursor, event = probe.read_log(path, {}, now)
            self.assertIsNone(event)
            with path.open("ab") as f:
                f.write(line[-5:])
            cursor, event = probe.read_log(path, cursor, now)
            self.assertIsNotNone(event)
            self.assertEqual(cursor["offset"], len(line))
            cursor, again = probe.read_log(path, cursor, now)
            self.assertEqual(event, again)
            path.rename(path.with_suffix(".old"))
            path.write_bytes(b"other line\n")
            cursor, retained = probe.read_log(path, cursor, now)
            self.assertEqual(cursor["offset"], len(b"other line\n"))
            self.assertEqual(retained, event)

    def test_age_units(self):
        self.assertEqual(probe.parse_age("1m30s"), 90)
        self.assertIsNone(probe.parse_age("never"))


if __name__ == "__main__":
    unittest.main()
