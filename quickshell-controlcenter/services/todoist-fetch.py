#!/usr/bin/env python3
"""Todoist fetch/mutate helper for the TodoistPanel (Quickshell).

Modes:
  (no args)          print JSON {"tasks": [...], "error": null}
  close <task_id>    mark a task done
  add <content>      create a task due today

Reads TODOIST_API_KEY from ~/.config/opencode/.env like the waybar pill.
IPv4-first connection (same reason as todoist-tasks.py).
"""
import datetime
import json
import os
import socket
import sys
import urllib.request

API = "https://api.todoist.com/api/v1/tasks"
ENV_FILE = os.path.expanduser("~/.config/opencode/.env")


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


def http_json(url, method="GET", data=None):
    key = os.environ.get("TODOIST_API_KEY", "")
    headers = {"Authorization": "Bearer " + key}
    body = None
    if data is not None:
        body = json.dumps(data).encode()
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(url, headers=headers, method=method, data=body)
    orig = socket.getaddrinfo

    def v4_only(*args, **kwargs):
        return [r for r in orig(*args, **kwargs) if r[0] == socket.AF_INET]

    socket.getaddrinfo = v4_only
    try:
        with urllib.request.urlopen(req, timeout=8) as resp:
            raw = resp.read()
            return json.loads(raw) if raw else None
    finally:
        socket.getaddrinfo = orig


def fetch():
    try:
        payload = http_json(API)
        items = payload.get("results", payload) if isinstance(payload, dict) else payload
        today = datetime.date.today().isoformat()
        tasks = []
        for t in items or []:
            due = t.get("due") or {}
            raw = (due.get("date") or "")[:10]
            if not raw or raw > today:
                continue  # only due-today / overdue, matching the bar pill
            tasks.append({
                "id": t.get("id"),
                "content": t.get("content", ""),
                "due": raw,
                "overdue": raw < today,
                "priority": t.get("priority", 1),
            })
        tasks.sort(key=lambda t: (-t["priority"], t["id"] or ""))
        return {"tasks": tasks, "error": None}
    except Exception as exc:
        return {"tasks": [], "error": str(exc)[:80]}


def close(task_id):
    try:
        http_json(f"{API}/{task_id}/close", method="POST")
        return {"ok": True, "error": None}
    except Exception as exc:
        return {"ok": False, "error": str(exc)[:80]}


def add(content):
    today = datetime.date.today().isoformat()
    try:
        http_json(API, method="POST", data={"content": content, "due_string": "today", "due_date": today})
        return {"ok": True, "error": None}
    except Exception as exc:
        return {"ok": False, "error": str(exc)[:80]}


def main():
    load_env()
    if len(sys.argv) >= 3 and sys.argv[1] == "close":
        print(json.dumps(close(sys.argv[2])))
    elif len(sys.argv) >= 3 and sys.argv[1] == "add":
        print(json.dumps(add(" ".join(sys.argv[2:]))))
    else:
        print(json.dumps(fetch()))


if __name__ == "__main__":
    main()
