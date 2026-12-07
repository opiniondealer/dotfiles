#!/usr/bin/env bash
# gp-balance.sh — GeraiKita GP balance for the waybar pill.
#
# Prints a short number for the bar and JSON on the tooltip. Cached for a minute
# so a redraw storm cannot hammer the API.
#
#   gp-balance.sh          -> bar text (e.g. "116k")
#   gp-balance.sh --json   -> full waybar JSON
set -euo pipefail

API="${GP_BALANCE_URL:-https://ai.geraikita.com/v1/balance}"
KEY_FILE="$HOME/.config/opencode/.env"
CACHE="/tmp/gp-balance.cache"
TTL=60

# --- credentials -------------------------------------------------------
# Prefer the environment, then the shared .env used by the other tooling.
KEY="${GP_API_KEY:-}"
if [ -z "$KEY" ] && [ -r "$KEY_FILE" ]; then
    KEY=$(grep -oP '^\s*GP_API_KEY\s*=\s*\K.*' "$KEY_FILE" 2>/dev/null | tr -d '"'"'"'' | head -1 || true)
fi
if [ -z "$KEY" ]; then
    printf '{"text":"󰂖 GP ?","tooltip":"GP_API_KEY not set","class":"err"}\n'
    exit 0
fi

# --- cache -------------------------------------------------------------
if [ -f "$CACHE" ] && [ $(( $(date +%s) - $(stat -c %Y "$CACHE") )) -lt $TTL ]; then
    cat "$CACHE"
    exit 0
fi

# --- fetch -------------------------------------------------------------
# Force IPv4 first: a broken v6 route makes curl hang until the timeout.
resp=$(curl -4 -sS --max-time 8 -H "Authorization: Bearer $KEY" "$API" 2>/dev/null || true)
[ -n "$resp" ] || resp=$(curl -sS --max-time 8 -H "Authorization: Bearer $KEY" "$API" 2>/dev/null || true)

if [ -z "$resp" ]; then
    printf '{"text":"󰂖 GP !","tooltip":"GP balance: network error","class":"err"}\n'
    exit 0
fi

out=$(printf '%s' "$resp" | jq -c '
  if .saldo_gp != null or .akun.saldo_gp != null then
    (.akun.saldo_gp // .saldo_gp) as $saldo |
    (.akun.gp_hadiah // 0) as $hadiah |
    (.akun.gp_bebas // 0) as $bebas |
    (.akun.pemakaian_hari_ini_gp // 0) as $pakai |
    (.akun.request_hari_ini // 0) as $req |
    (.bisa_dipakai // true) as $ok |
    {
      text: (if $saldo >= 1000000 then "󰂖 " + (($saldo/1000000*10|round)/10|tostring) + "M"
             elif $saldo >= 1000 then "󰂖 " + (($saldo/1000*100|round)/100|tostring) + "k"
             else "󰂖 " + ($saldo|tostring) end),
      tooltip: ("Saldo: " + ($saldo|tostring) + " GP\n"
                + "Hadiah: " + ($hadiah|tostring) + " GP\n"
                + "Bebas: " + ($bebas|tostring) + " GP\n"
                + "Pakai hari ini: " + ($pakai|tostring) + " GP (" + ($req|tostring) + " req)\n"
                + (if $ok then "Status: aktif" else "Status: TIDAK BISA DIPAKAI" end)),
      class: (if $ok then "ok" else "err" end)
    }
  else
    {text:"󰂖 GP ?", tooltip:("Unexpected response: " + (.|tostring|.[0:120])), class:"err"}
  end' 2>/dev/null || true)

if [ -z "$out" ]; then
    printf '{"text":"󰂖 GP !","tooltip":"GP balance: bad response","class":"err"}\n'
    exit 0
fi

printf '%s\n' "$out" | tee "$CACHE"
