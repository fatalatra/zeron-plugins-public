"""Read-only local Zeron telemetry. No provider calls, credentials or chat reads."""
from __future__ import annotations

import datetime as dt
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time

MAX_LOG_BYTES = 96 * 1024
RECENT_SECONDS = 120


def parse_age(value: str) -> int | None:
    if value == "never":
        return None
    parts = re.findall(r"(\d+)(ms|s|m|h|d)", value)
    if not parts:
        return None
    return int(sum(int(n) * {"ms": .001, "s": 1, "m": 60, "h": 3600, "d": 86400}[u] for n, u in parts))


def parse_sync(text: str) -> dict:
    workspace = re.search(r"^Workspace:\s+(.+)$", text, re.M)
    if not workspace:
        return {"state": "unknown", "detail": "Движок ответил, но состояние синхронизации не сообщено."}
    line = workspace.group(1)
    if re.match(r"DISCONNECTED\b", line, re.I):
        state = "disconnected"
    elif re.match(r"connected\b", line, re.I):
        state = "connected"
    else:
        state = "unknown"
    ack = re.search(r"acked\s+(\S+)\s+ago", line)
    drops = re.search(r"drops\s+(\d+)", line)
    rejoins = re.search(r"rejoins\s+(\d+)", line)
    return {"state": state, "ack_age": parse_age(ack.group(1)) if ack else None,
            "drops": int(drops.group(1)) if drops else None,
            "rejoins": int(rejoins.group(1)) if rejoins else None}


def provider_event(line: str, now: int) -> dict | None:
    # Only harness log records; don't interpret arbitrary chat text or usage probes.
    match = re.match(r"^(\S+)\s+(?:INFO|WARN|ERROR)\s+zeron_harness::(codex|acp|claude_code)(?:::|:)\s*(.*)$", line)
    if not match:
        return None
    stamp, provider, body = match.groups()
    if not re.search(r"Broken pipe|stream disconnected|websocket closed|connection reset|network error|connect(?:ion)? timed out", body, re.I):
        return None
    try:
        at = int(dt.datetime.fromisoformat(stamp.replace("Z", "+00:00")).timestamp())
    except ValueError:
        return None
    if at > now + 5 or now - at > 24 * 3600:
        return None
    name = {"codex": "Codex", "claude_code": "Claude Code", "acp": "ACP-агент"}[provider]
    retry = "retrying" in body.lower()
    # Fixed descriptions only: no raw log text, tokens, paths or prompts leave here.
    return {"provider": name, "at": at, "retry": retry,
            "summary": "Обрыв потока; агент сообщал о повторе запроса." if retry else "В журнале агента отмечена сетевая ошибка."}


def read_log(path: Path, previous: dict, now: int) -> tuple[dict, dict | None]:
    event = previous.get("event")
    if not isinstance(event, dict) or not isinstance(event.get("at"), (int, float)) or not 0 <= now - event["at"] <= 86400:
        event = None
    try:
        with path.open("rb") as stream:
            stat = os.fstat(stream.fileno())
            start = previous.get("offset", 0)
            same = previous.get("inode") == stat.st_ino
            valid = same and isinstance(start, int) and 0 <= start <= stat.st_size
            if not valid:
                start = max(0, stat.st_size - MAX_LOG_BYTES)
            else:
                start = max(start, stat.st_size - MAX_LOG_BYTES)
            stream.seek(start)
            data = stream.read(MAX_LOG_BYTES)
            # Leave an incomplete record for the next read, including split UTF-8.
            end = data.rfind(b"\n") + 1
            chunk = data[:end]
            # A tail or rotated file can start inside a record.
            for line in chunk.decode("utf-8", errors="replace").splitlines():
                found = provider_event(line, now)
                if found and (not event or found["at"] >= event["at"]):
                    event = found
            return {"inode": stat.st_ino, "offset": start + end, "event": event}, event
    except OSError:
        return {"event": event}, event


def classify(sync: dict, event: dict | None, now: int, previous: dict) -> tuple[str, str, int | None]:
    unstable_at = previous.get("unstable_at")
    old_drops, drops = previous.get("drops"), sync.get("drops")
    if isinstance(old_drops, int) and isinstance(drops, int) and drops > old_drops:
        unstable_at = now
    if sync["state"] == "disconnected":
        return "danger", "Синхронизация отключена", unstable_at
    if sync["state"] != "connected":
        return "neutral", "Состояние связи неизвестно", unstable_at
    if event and 0 <= now - event["at"] <= RECENT_SECONDS:
        return "warning", "Недавно был сетевой сбой агента", unstable_at
    if isinstance(unstable_at, (int, float)) and 0 <= now - unstable_at <= RECENT_SECONDS:
        return "warning", "Синхронизация восстановилась после обрыва", unstable_at
    ack = sync.get("ack_age")
    if not isinstance(ack, int) or ack > 60:
        return "warning", "Подключено; свежего подтверждения обмена нет", unstable_at
    return "success", "Обмен с синхронизацией Zeron подтверждён", unstable_at


def collect(previous: dict) -> dict:
    now = int(time.time())
    exe = Path("/Applications/Zeron.app/Contents/MacOS/zeron")
    command = str(exe) if exe.is_file() else shutil.which("zeron")
    sync = {"state": "unknown"}
    engine = "unknown"
    if command:
        try:
            result = subprocess.run([command, "sync"], capture_output=True, text=True, timeout=5)
            if result.returncode == 0:
                engine = "responding"
                sync = parse_sync(result.stdout)
        except (OSError, subprocess.TimeoutExpired):
            pass
    cursor, event = read_log(Path.home() / ".zeron/logs/zeron-engine.log", previous, now)
    tone, headline, unstable_at = classify(sync, event, now, previous)
    cursor.update(drops=sync.get("drops"), unstable_at=unstable_at)
    return {"checked_at": now, "engine": engine, "sync": sync,
            "event": event, "tone": tone, "headline": headline, "cursor": cursor}


if __name__ == "__main__":
    try:
        request = json.loads(sys.stdin.read(16384) or "{}")
        previous = request.get("cursor", {})
        if not isinstance(previous, dict):
            previous = {}
        print(json.dumps(collect(previous), ensure_ascii=False))
    except Exception:
        # Never dump exceptions or a subprocess' stderr into the interface.
        print(json.dumps({"checked_at": int(time.time()), "tone": "neutral",
                          "headline": "Проверка недоступна", "engine": "unknown",
                          "sync": {"state": "unknown"}, "cursor": {}}, ensure_ascii=False))
