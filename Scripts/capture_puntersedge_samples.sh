#!/bin/bash
# capture_puntersedge_samples.sh
# Captures raw PuntersEdge responses for use as test fixtures: tomorrow's
# acceptance card, one race's field form, and the day's best odds. Run it
# yourself in Terminal; it prompts for the API key so the key is never typed
# on the command line, stored, or shown.
#
# Costs about 8 credits (acceptances 2, form 3, best odds 3). Set ALL=1 to
# also refresh the older events and results samples (a few credits more).
# Output goes OUTSIDE the repo (default /tmp/tipchecker-samples) because raw
# responses must be reviewed and trimmed before becoming fixtures.
#
# Usage: bash Scripts/capture_puntersedge_samples.sh [output-dir] [results-date yyyy-MM-dd]

set -euo pipefail
OUT="${1:-/tmp/tipchecker-samples}"
RESULTS_DATE="${2:-$(TZ=Australia/Sydney date -v-1d +%Y-%m-%d)}"
BASE="https://api.puntersedge.online"

mkdir -p "$OUT"
if [ ! -t 0 ]; then
  echo "Run this in the macOS Terminal app: it needs a terminal to ask for the key without showing it." >&2
  exit 1
fi
read -r -s -p "PuntersEdge API key (input hidden): " KEY
echo
[ -n "$KEY" ] || { echo "No key entered."; exit 1; }
# Escape \ and " so the key is safe inside curl's quoted config syntax.
CURL_KEY="${KEY//\\/\\\\}"
CURL_KEY="${CURL_KEY//\"/\\\"}"

fetch() {
  local name="$1" path="$2"
  # Security: the key reaches curl as a config line on stdin (`-K -`), never
  # as an argument, so other processes can't see it with `ps`. `printf` is a
  # shell builtin, so it doesn't start a process either. Response headers are
  # saved separately so the credits count can be checked; they hold no key.
  printf 'header = "X-API-Key: %s"\n' "$CURL_KEY" |
  curl -sS --fail-with-body --max-time 30 -K - \
    -H "Accept: application/json" \
    -D "$OUT/$name.headers.txt" \
    -o "$OUT/$name.json" \
    "$BASE$path" && echo "Saved $name ($(wc -c < "$OUT/$name.json") bytes)"
}

TOMORROW="$(TZ=Australia/Sydney date -v+1d +%Y-%m-%d)"
fetch acceptances "/v1/racing/acceptances?date=$TOMORROW"
# The first race on tomorrow's card names the race for the form sample.
# Python runs isolated (-I) because it reads a downloaded file.
FORM_QUERY="$(python3 -I -c '
import json, sys, urllib.parse
card = json.load(open(sys.argv[1]))
meeting = card["meetings"][0]
race = meeting["races"][0]
print(urllib.parse.urlencode({"venue": meeting["venue"], "meeting_date": card["date"], "race_number": race["race_number"]}))
' "$OUT/acceptances.json")"
fetch form "/v1/racing/form?$FORM_QUERY"
fetch best-odds-day "/v1/racing/best-odds?categories=horse&country=AU&include_unresolved=true&hours_ahead=24&num_races=150"
if [ "${ALL:-0}" = "1" ]; then
  fetch events "/v1/racing/events?hours_ahead=24&categories=horse&country=AU"
  fetch results "/v1/racing/results?categories=horse&country=AU&date=$RESULTS_DATE&limit=200"
fi
unset KEY CURL_KEY

grep -i "x-credits-remaining" "$OUT"/*.headers.txt || true
echo "Done. Files are in $OUT"
