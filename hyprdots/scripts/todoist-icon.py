#!/usr/bin/env python3
"""Todoist bar icon for waybar (icon-only, state via class).

class "ok"      = has tasks due/overdue (colored by CSS)
class "empty"   = nothing due
class "err"     = API/key error

Env: TODOIST_API_KEY from ~/.config/opencode/.env
"""
import datetime, json, os, socket, sys, time, urllib.request

API = "https://api.todoist.com/api/v1/tasks"
ENV_FILE = os.path.expanduser("~/.config/opencode/.env")
REFRESH = 30.0
ICON_OK = "\U000f0132"      # checkbox_marked_circle
ICON_EMPTY = "\U000f0133"   # checkbox_blank_circle_outline
ICON_ERR = "\U000f0156"     # alert_circle

def load_env():
    if os.environ.get("TODOIST_API_KEY"):
        return
    try:
        with open(ENV_FILE) as fh:
            for line in fh:
                line = line.strip()
                if line.startswith("TODOIST_API_KEY="):
                    os.environ["TODOIST_API_KEY"] = line.split("=", 1)[1].strip().strip("'\"")
                    return
    except OSError:
        pass

def http_json(url):
    key = os.environ.get("TODOIST_API_KEY", "")
    req = urllib.request.Request(url, headers={"Authorization": "Bearer " + key})
    orig = socket.getaddrinfo
    def v4_only(*a, **k):
        return [r for r in orig(*a, **k) if r[0] == socket.AF_INET]
    socket.getaddrinfo = v4_only
    try:
        with urllib.request.urlopen(req, timeout=8) as resp:
            return json.load(resp)
    finally:
        socket.getaddrinfo = orig

def emit(text, tooltip, cls):
    print(json.dumps({"text": text, "tooltip": tooltip, "class": cls}), flush=True)

def main():
    load_env()
    while True:
        try:
            payload = http_json(API)
            items = payload.get("results", payload) if isinstance(payload, dict) else payload
            today = datetime.date.today().isoformat()
            n = sum(1 for t in (items or [])
                    if (t.get("due") or {}).get("date", "")[:10]
                    and (t.get("due") or {}).get("date", "")[:10] <= today)
            n_overdue = sum(1 for t in (items or [])
                            if (t.get("due") or {}).get("date", "")[:10] and
                            (t.get("due") or {}).get("date", "")[:10] < today)
            if n > 0:
                tip = f"{n} task(s) due/overdue" + (f" ({n_overdue} overdue)" if n_overdue else "")
                emit(ICON_OK, tip, "ok")
            else:
                emit(ICON_EMPTY, "Nothing due today", "empty")
        except Exception as exc:
            emit(ICON_ERR, "Todoist: " + str(exc)[:60], "err")
        time.sleep(REFRESH)

if __name__ == "__main__":
    try:
        main()
    except (BrokenPipeError, KeyboardInterrupt):
        sys.exit(0)
