#!/usr/bin/env python3
"""Run the synthetic layout pilot in a fresh headless Chrome profile."""
import argparse
from dataclasses import dataclass
from datetime import datetime, timezone
import html
import json
from pathlib import Path
import re
import subprocess
from tempfile import TemporaryDirectory
from urllib.parse import urlencode

ROOT = Path(__file__).resolve().parent
CHROME = Path("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")

@dataclass(frozen=True)
class Scenario:
    id: str
    sidebar: int
    lines: int
    fault: str = ""

SCENARIOS = (
    Scenario("narrow-rest", 242, 1),
    Scenario("narrow-expanded", 242, 8),
    Scenario("wide-expanded", 375, 8),
    Scenario("composer-regression", 242, 8, "composerBug"),
    Scenario("sidebar-regression", 242, 8, "sidebarBug"),
)

def run_case(chrome, case, output, profile):
    query = {"sidebar": case.sidebar, "lines": case.lines}
    if case.fault:
        query[case.fault] = "1"
    uri = (ROOT / "fixtures/layout.html").as_uri() + "?" + urlencode(query)
    screenshot = output / f"{case.id}.png"
    cmd = [
        str(chrome), "--headless", "--disable-background-networking",
        "--disable-component-update", "--disable-sync", "--no-first-run",
        "--no-default-browser-check", "--no-proxy-server", "--window-size=900,600",
        "--force-device-scale-factor=1", f"--user-data-dir={profile}",
    ]
    reply = subprocess.run(cmd + ["--dump-dom", uri], text=True, capture_output=True,
                           check=True, timeout=25)
    match = re.search(r'<pre id="report" hidden="">(.*?)</pre>', reply.stdout, re.S)
    if not match:
        raise RuntimeError(f"No measurements from {case.id}")
    data = json.loads(html.unescape(match[1]))
    if abs(data["sidebar_width_px"] - case.sidebar) > 1:
        raise RuntimeError(f"Browser set unexpected sidebar width for {case.id}")
    labels_ok = all(row["label"] == (row["project"][0] if case.sidebar < 272 else row["project"])
                    for row in data["rows"])
    checks = {
        "composer": data["tail_in_scroll"] and data["tail_to_editor_px"] >= 0,
        "sidebar": len(data["rows"]) == 2 and labels_ok
                   and all(row["title_width_px"] >= 60 for row in data["rows"]),
    }
    subprocess.run(cmd + [f"--screenshot={screenshot}", uri], capture_output=True,
                   check=True, timeout=25)
    if not screenshot.is_file() or screenshot.stat().st_size == 0:
        raise RuntimeError(f"No screenshot from {case.id}")
    return {"case": case.id, "injected_fault": case.fault or None, "measurements": data,
            "checks": checks, "screenshot": screenshot.name}

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="New directory for JSON and screenshots")
    parser.add_argument("--chrome", type=Path, default=CHROME)
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=False)
    with TemporaryDirectory(prefix="layout-bot-chrome-") as profiles:
        results = [run_case(args.chrome, case, output, Path(profiles) / case.id)
                   for case in SCENARIOS]
    expected = {
        "composer-regression": {"composer": False, "sidebar": True},
        "sidebar-regression": {"composer": True, "sidebar": False},
    }
    ok = all(r["checks"] == expected.get(r["case"], {"composer": True, "sidebar": True})
             for r in results)
    (output / "evidence.json").write_text(json.dumps({
        "scope": "synthetic browser fixture; not a native Zeron measurement",
        "timestamp_utc": datetime.now(timezone.utc).isoformat(),
        "results": results, "expectations_met": ok,
    }, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    for r in results:
        print(r["case"], r["checks"], "gap px:", r["measurements"]["tail_to_editor_px"])
    print(output / "evidence.json")
    return int(not ok)

if __name__ == "__main__":
    raise SystemExit(main())
