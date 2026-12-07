"""Every signed-in coding account's quota, through Zeron's local engine."""
from datetime import datetime
import importlib.util
import json
import math
from pathlib import Path
import sys
import time

sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("all_usage_ipc", Path(__file__).with_name("ipc.py"))
ipc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ipc)

NAMES = {"codex": "Codex", "claude-code": "Claude", "cursor": "Cursor", "devin": "Devin", "grok": "Grok",
         "pi": "Pi", "hermes": "Hermes", "opencode": "OpenCode", "antigravity": "Antigravity"}
ORDER = ["claude-code", "codex", "devin", "grok", "cursor", "pi", "hermes", "opencode", "antigravity"]


def epoch(value):
    try:
        return datetime.fromisoformat(value.replace("Z", "+00:00")).timestamp()
    except (ValueError, TypeError, AttributeError):
        return None


def date_text(value):
    return datetime.fromtimestamp(value).astimezone().strftime("%a %H:%M") if value else None


def normalize(account, now):
    harness = account.get("harness") or "?"
    fetched = account.get("usageFetchedAt")
    fetched = fetched / 1000 if isinstance(fetched, (int, float)) else None
    windows = []
    for window in account.get("usageWindows", []):
        used = window.get("usedFraction")
        if isinstance(used, bool) or not isinstance(used, (int, float)) or not math.isfinite(used):
            continue
        reset = epoch(window.get("resetsAt"))
        windows.append({"label": window.get("label") or "Usage",
                        "left": int(math.floor((1 - min(1, max(0, used))) * 100 + 0.5)),
                        "reset": reset, "resetText": date_text(reset)})
    stale = not fetched or now - fetched > 600 or bool(account.get("usageError"))
    stale = stale or any(w["reset"] and w["reset"] <= now for w in windows)
    return {"harness": harness, "name": NAMES.get(harness, harness), "plan": account.get("planLabel") or "",
            "windows": windows, "left": min((w["left"] for w in windows), default=None),
            "fetched": fetched, "updatedText": date_text(fetched), "stale": bool(stale),
            "note": (account.get("usageError") or "")[:160]}


def read_all(args):
    now = time.time()
    snapshot = ipc.EngineIPC().request("ListAgentAccounts", {"forceUsage": bool(args.get("force"))})
    by_harness = {}
    for a in snapshot.get("accounts", []):
        if a.get("active"):
            by_harness.setdefault(a.get("harness"), []).append(a)
    accounts = []
    for harness, found in by_harness.items():
        if len(found) == 1:
            accounts.append(normalize(found[0], now))
        else:
            accounts.append({"harness": harness, "name": NAMES.get(harness, harness), "windows": [], "left": None,
                             "stale": True, "note": "Several active accounts; usage can't be attributed to one."})
    accounts.sort(key=lambda a: (ORDER.index(a["harness"]) if a["harness"] in ORDER else 99, a["name"]))
    return {"accounts": accounts, "fetched": now, "updatedText": date_text(now)}


if __name__ == "__main__":
    try:
        result = read_all(json.load(sys.stdin))
    except Exception:
        result = {"accounts": [], "error": "Could not read Zeron’s local account-usage feed."}
    print(json.dumps(result, ensure_ascii=False))
