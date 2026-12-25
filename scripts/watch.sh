#!/usr/bin/env bash
# Kirim banyak request lalu hitung berapa yang dijawab tiap versi.
# Kompatibel bash 3.2 (macOS) maupun bash 4+.
# Pakai:  scripts/watch.sh <URL> [jumlah_request] [jeda_detik]
# Cloud Run privat:  ID_TOKEN=$(gcloud auth print-identity-token) scripts/watch.sh <URL>
set -u
URL="${1:?usage: watch.sh <URL> [count] [sleep]}"
COUNT="${2:-40}"
PAUSE="${3:-1}"
AUTH=""
[ -n "${ID_TOKEN:-}" ] && AUTH="Authorization: Bearer ${ID_TOKEN}"
LOG="$(mktemp)"; trap 'rm -f "$LOG"' EXIT
for i in $(seq 1 "$COUNT"); do
  if [ -n "$AUTH" ]; then
    out=$(curl -s -m 5 -w ' http=%{http_code}' -H "$AUTH" "$URL" || true)
  else
    out=$(curl -s -m 5 -w ' http=%{http_code}' "$URL" || true)
  fi
  code="${out##*http=}"
  if [ "$code" = "200" ]; then
    label=$(printf '%s' "$out" | sed -n 's/.*version=\([^ |]*\).*/version=\1/p')
    [ -z "$label" ] && label="200 (tanpa versi)"
  else
    label="HTTP $code"
  fi
  echo "$label" >> "$LOG"
  printf '%3d  %s\n' "$i" "$label"
  sleep "$PAUSE"
done
echo; echo "== Ringkasan =="
sort "$LOG" | uniq -c | awk '{c=$1; $1=""; sub(/^ /,""); printf "%-22s %d\n", $0, c}'
