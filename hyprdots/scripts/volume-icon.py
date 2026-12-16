#!/usr/bin/env python3
"""Volume bar icon for waybar (icon-only, streaming JSON).

Icon reflects output volume level + mute state. Reads wpctl once per second
(same cadence as Audio service).
"""
import json
import re
import subprocess
import sys
import time

ICONS = {
    "muted": "\U000f0f38",   # 󰸈 volume-off
    "low": "\U000f057f",     # 󰕿
    "mid": "\U000f0580",     # 󰖀
    "high": "\U000f057e",    # 󰕾
}


def get_volume():
    try:
        out = subprocess.run(
            ["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"],
            capture_output=True, text=True, timeout=4,
        ).stdout.strip()
        m = re.search(r"Volume:\s*([0-9.]+)", out)
        vol = float(m.group(1)) if m else 0.0
        muted = "[MUTED]" in out
        return vol, muted
    except Exception:
        return 0.0, False


def emit(text, tooltip):
    print(json.dumps({"text": text, "tooltip": tooltip}), flush=True)


def main():
    while True:
        vol, muted = get_volume()
        pct = round(vol * 100)
        if muted or pct == 0:
            icon = ICONS["muted"]
        elif pct < 33:
            icon = ICONS["low"]
        elif pct < 66:
            icon = ICONS["mid"]
        else:
            icon = ICONS["high"]
        tip = "Volume %d%%%s" % (pct, " (muted)" if muted else "")
        emit(icon, tip)
        time.sleep(1)


if __name__ == "__main__":
    try:
        main()
    except (BrokenPipeError, KeyboardInterrupt):
        sys.exit(0)
