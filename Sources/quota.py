import concurrent.futures
import datetime as dt
import json
import os
from pathlib import Path
import selectors
import signal
import shutil
import subprocess
import time

def cli(name):
    user = Path.home()
    directories = [user / ".local/bin", user / "bin", Path("/opt/homebrew/bin"),
                   Path("/usr/local/bin"), user / ".npm-global/bin",
                   user / ".volta/bin", user / ".asdf/shims"]
    directories.extend(sorted((user / ".nvm/versions/node").glob("*/bin"), reverse=True))
    search = os.pathsep.join([*(str(directory) for directory in directories),
                              os.environ.get("PATH", "/usr/bin:/bin")])
    executable = shutil.which(name, path=search)
    if not executable:
        raise FileNotFoundError(name)
    return executable

def codex():
    with subprocess.Popen([cli("codex"), "app-server"], stdin=subprocess.PIPE,
                          stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                          start_new_session=True, cwd=Path.home()) as process:
        try:
            messages = [
                {"id": 0, "method": "initialize", "params": {
                    "clientInfo": {"name": "quota_card", "version": "1.0"}}},
                {"method": "initialized"},
                {"id": 1, "method": "account/rateLimits/read"},
            ]
            process.stdin.write(b"".join(json.dumps(m).encode() + b"\n" for m in messages))
            process.stdin.flush()
            deadline = time.monotonic() + 20
            pending = b""
            with selectors.DefaultSelector() as selector:
                selector.register(process.stdout, selectors.EVENT_READ)
                while selector.select(max(0, deadline - time.monotonic())):
                    chunk = os.read(process.stdout.fileno(), 65536)
                    if not chunk:
                        break
                    pending += chunk
                    while b"\n" in pending:
                        line, pending = pending.split(b"\n", 1)
                        reply = json.loads(line)
                        if reply.get("id") == 1:
                            return codex_rows(reply["result"]["rateLimits"])
                    if time.monotonic() >= deadline:
                        break
            raise RuntimeError("Codex quota unavailable")
        finally:
            if process.poll() is None:
                os.killpg(process.pid, signal.SIGKILL)

def codex_rows(limits):
    rows = []
    for key in ("primary", "secondary"):
        window = limits.get(key)
        if not window:
            continue
        minutes = window.get("windowDurationMins")
        name = {300: "5 小时", 10080: "每周"}.get(minutes, f"{minutes} 分钟" if minutes else "额度")
        slot = {300: "codex-5h", 10080: "codex-weekly"}.get(minutes)
        rows.append(dict(name=name, slot=slot, percent=100 - window["usedPercent"],
                         reset=window.get("resetsAt")))
    return rows

def antigravity():
    output = subprocess.check_output([cli("agy"), "usage", "--json"],
                                     stderr=subprocess.DEVNULL, timeout=20, cwd=Path.home())
    groups = json.loads(output)["command"]["data"]["groups"]
    rows = []
    for group in groups:
        for bucket in sorted(group["buckets"], key=lambda item: item["window"] != "5h"):
            name = {"5h": "5 小时", "weekly": "每周"}.get(bucket["window"], bucket["window"])
            stamp = bucket.get("reset_time")
            model = group["name"].replace(" Models", "").replace("Claude and GPT models", "Claude / GPT")
            slot = bucket.get("id")
            if slot not in {"gemini-5h", "gemini-weekly", "3p-5h", "3p-weekly"}:
                prefix = {"Gemini": "gemini", "Claude / GPT": "3p"}.get(model)
                window = bucket["window"]
                slot = f"{prefix}-{window}" if prefix and window in {"5h", "weekly"} else None
            rows.append(dict(name=f"{model} · {name}", slot=slot,
                             percent=bucket["remaining_fraction"] * 100,
                             reset=dt.datetime.fromisoformat(stamp.replace("Z", "+00:00")).timestamp() if stamp else None))
    return rows

def fetch(provider):
    try:
        rows = provider()
        return {"rows": rows, "updated": time.time()} if rows else None
    except (OSError, ValueError, KeyError, RuntimeError, TypeError, subprocess.SubprocessError):
        return None

if __name__ == "__main__":
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        print(json.dumps(dict(zip(("codex", "agy"), pool.map(fetch, (codex, antigravity))))))
