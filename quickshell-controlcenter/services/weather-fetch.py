#!/usr/bin/env python3
"""Weather fetch helper for WeatherPanel (Quickshell).

Prints JSON with current conditions + 3-day forecast from wttr.in.
Cache shared with the waybar weather module (/tmp/waybar-weather.json).
"""
import json
import socket
import sys
import time
import urllib.request

URL = "https://wttr.in/?format=j1"
CACHE = "/tmp/waybar-weather.json"
TTL = 900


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


GEO_URL = "http://ip-api.com/json/?fields=city"


def city_name(wttr_city):
    """City name from public-IP geo lookup (wttr's areaName is a suburb).
    Falls back to wttr's own area name."""
    try:
        return v4_first_get(GEO_URL, timeout=6).get("city") or wttr_city
    except Exception:
        return wttr_city


def fetch():
    d = v4_first_get(URL)
    c = d["current_condition"][0]
    area = d["nearest_area"][0]
    return {
        "city": city_name(area["areaName"][0]["value"]),
        "country": area["country"][0]["value"],
        "temp": c["temp_C"],
        "feels": c["FeelsLikeC"],
        "humidity": c["humidity"],
        "wind": c["windspeedKmph"],
        "winddir": c.get("winddir16Point", ""),
        "desc": c["weatherDesc"][0]["value"],
        "code": int(c["weatherCode"]),
        "forecast": [
            {
                "date": w["date"],
                "min": w["mintempC"],
                "max": w["maxtempC"],
                "code": int(w["hourly"][4]["weatherCode"]),
            }
            for w in d.get("weather", [])[:3]
        ],
    }


def main():
    data = read_cache()
    if data is None:
        try:
            data = fetch()
            write_cache(data)
            data["_cached"] = False
        except Exception as exc:
            print(json.dumps({"error": str(exc)[:80]}))
            sys.exit(0)
    else:
        data["_cached"] = True
    print(json.dumps(data))


if __name__ == "__main__":
    main()
