"""Run UI contracts in an isolated official Luau VM, never in Zeron."""
import os
from pathlib import Path
import subprocess

root = Path(__file__).resolve().parent
compiler = Path(os.environ.get("LUAU_BIN", str(root / ".checks/luau")))
if not compiler.is_file():
    raise SystemExit("Provide the official Luau CLI through LUAU_BIN; nothing was run in Zeron.")
checks = root / ".checks"
checks.mkdir(exist_ok=True)
harness = (root / "ui-smoke.luau").read_text()
assert harness.count("-- @PLUGIN_CODE@") == 1
script = harness.replace("-- @PLUGIN_CODE@", (root / "init.luau").read_text())
target = checks / "ui-smoke-run.luau"
target.write_text(script)
subprocess.run([str(compiler), str(target)], cwd=root, check=True)
