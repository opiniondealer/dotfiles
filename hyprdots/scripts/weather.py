#!/usr/bin/env python3
"""Weather bar module for waybar (custom, streaming JSON).

Shows: {icon} {temp}deg  next to the clock (consumed by custom/datetime? No —
this module outputs the weather part only; the clock module stays separate and
the weather module sits BEFORE it in modules-left).

Data: wttr.in format=j1, cached 15 min in /tmp/waybar-weather.json so repeated
waybar restarts don't hammer wttr (it rate-limits).
Location: wttr.in auto-detects from public IP (geoclue is broken on this
machine — hangs on D-Bus).
Output: icon mapped from weatherCode, temperature. Tooltip full condition.
"""
import datetime
import json
import os
import socket
import sys
import time
import urllib.request

CACHE = "/tmp/waybar-weather.json"
TTL = 900  # 15 min
URL = "https://wttr.in/?format=j1"
GEO_URL = "http://ip-api.com/json/?fields=city"

# WMO weatherCode -> MDI icon (render-tested on this font)
ICONS = [
    (200, "\U000f067e"),  # 󰙾 thunderstorm
    (300, "\U000f0592"),  # 󰖂 drizzle (drops)
    (500, "\U000f0597"),  # 󰖗 rain (cloud + drops)
    (600, "\U000f0598"),  # 󰖘 snow
    (700, "\U000f0591"),  # 󰖑 fog/mist
    (800, "\U000f05a8"),  # 󰖨 clear (sun)
    (801, "\U000f0595"),  # 󰖕 partly cloudy
    (803, "\U000f0590"),  # 󰖐 cloudy
    (900, "\U000f0590"),  # fallback
]


def icon_for(code: int) -> str:
    for threshold, icon in ICONS:
        if code < threshold:
            return icon
    return "󰖐"


def emit(text, tooltip, cls):
    print(json.dumps({"text": text, "tooltip": tooltip, "class": cls}), flush=True)


def v4_first_get(url, timeout=15):
    orig = socket.getaddrinfo

    def v4_only(*a, **k):
        return [r for r in orig(*a, **k) if r[0] == socket.AF_INET]

    socket.getaddrinfo = v4_only
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "curl/8"})
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return json.load(resp)
    finally:
        socket.getaddrinfo = orig


def city_name(wttr_city):
    """City from public-IP lookup; wttr areaName is a suburb."""
    try:
        return v4_first_get(GEO_URL, timeout=6).get("city") or wttr_city
    except Exception:
        return wttr_city


def fetch():
    d = v4_first_get(URL)
    c = d["current_condition"][0]
    area = d["nearest_area"][0]
    city = city_name(area["areaName"][0]["value"])
    days = d.get("weather", [])[:3]
    forecast = [
        {
            "date": w["date"],
            "min": w["mintempC"],
            "max": w["maxtempC"],
            "code": int(w["hourly"][4]["weatherCode"]),
        }
        for w in days
    ]
    return {
        "city": city,
        "country": area["country"][0]["value"],
        "temp": c["temp_C"],
        "feels": c["FeelsLikeC"],
        "humidity": c["humidity"],
        "wind": c["windspeedKmph"],
        "winddir": c.get("winddir16Point", ""),
        "desc": c["weatherDesc"][0]["value"],
        "code": int(c["weatherCode"]),
        "forecast": forecast,
    }


def read_cache():
    try:
        with open(CACHE) as fh:
            data = json.load(fh)
        if time.time() - data.get("_ts", 0) < TTL:
            return data.get("data")
    except Exception:
        pass
    return None


def write_cache(data):
    try:
        with open(CACHE, "w") as fh:
            json.dump({"_ts": time.time(), "data": data}, fh)
    except Exception:
        pass


def render(data):
    icon = icon_for(data["code"])
    tip_lines = [
        f"{data['city']}, {data['country']}",
        f"{data['desc']} - {data['temp']}C (feels {data['feels']}C)",
        f"wind {data['wind']} km/h {data['winddir']}, humidity {data['humidity']}%",
    ]
    for f in data["forecast"]:
        d = datetime.date.fromisoformat(f["date"]).strftime("%a")
        tip_lines.append(f"{d}: {f['min']}..{f['max']}C")
    emit(f"{icon} {data['temp']}°", "\n".join(tip_lines), "ok")


def main():
    while True:
        data = read_cache()
        if data is None:
            try:
                data = fetch()
                write_cache(data)
            except Exception as exc:
                emit("󰖐 ?", "weather: " + str(exc)[:60], "err")
                time.sleep(300)
                continue
        render(data)
        # re-render periodically (temp changes rarely; cache drives freshness)
        time.sleep(120)


if __name__ == "__main__":
    try:
        main()
    except (BrokenPipeError, KeyboardInterrupt):
        sys.exit(0)
