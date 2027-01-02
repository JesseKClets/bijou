#!/usr/bin/env bash
# Pairs once and takes a screenshot of each screen, in the simulator $SIM with the app installed.
# Usage: scripts/screenshots.sh <output folder> <clips folder>
set -euo pipefail
shots=$1 clips=$2
app=io.github.jesseklets.bijou.tv
addon=(-addon http://localhost:8099/manifest.json)
mkdir -p "$shots"
scripts/fake-addon.py "$clips" 8099 > "$shots/addon.txt" 2>&1 &
trap 'kill $(jobs -p) 2>/dev/null || true' EXIT

shoot() { xcrun simctl io "$SIM" screenshot "$1" 2>/dev/null; }
running() { xcrun simctl spawn "$SIM" launchctl list | grep -qE "^[0-9]+.*$app"; }

# start <log> <arguments>: starting over a running app sometimes leaves the home screen on top.
start() {
  local log=$1; shift
  xcrun simctl terminate "$SIM" "$app" 2>/dev/null || true
  for _ in {1..40}; do running || break; sleep 0.25; done
  sleep 1  # the home screen notices a little later
  : > "$log"
  xcrun simctl launch --console-pty "$SIM" "$app" -setupDone YES "$@" > "$log" 2>&1 &
}
# said <log> <text> <seconds>: waits until the app prints it. A debug build says READY and the screen's name when that is visible and loaded.
said() {
  for ((i = 0; i < $3 * 4; i++)); do grep -q "$2" "$1" && return; sleep 0.25; done
  return 1
}
# still <file>: waits until the picture stops changing, because posters arrive later.
still() {
  local before="" now same=0
  for _ in {1..15}; do
    shoot "$1"
    now=$(cksum < "$1")
    if [[ $now == "$before" ]]; then same=$((same + 1)); else same=0; fi
    [[ $same -lt 2 ]] || return 0
    before=$now
  done
}
# page <name> <screen> <arguments>: one try more if that screen does not come up.
page() {
  local name=$1 screen=$2 log; shift 2
  log="$shots/$name.txt"
  start "$log" "$@"
  if ! said "$log" "READY $screen" 25; then
    shoot "$shots/$name-failed.png" || true
    echo "$name: not visible, starting once more"
    start "$log" "$@"
    said "$log" "READY $screen" 25 || { echo "$name: FAILED" >&2; failed=1; return 0; }
  fi
  echo "$name: ready after ${SECONDS}s"
}
failed=0

# One real pairing: read the address, and send a link like a phone does.
start "$shots/pairing.txt" -tab settings -pair YES
said "$shots/pairing.txt" PAIRING 40 || { echo "No pairing code" >&2; exit 1; }
url=$(grep -oE 'PAIRING http[^[:space:]]+' "$shots/pairing.txt" | head -1 | cut -d' ' -f2)
still "$shots/pairing.png"
# expect <name> <status> <curl arguments>
expect() {
  local name=$1 wanted=$2 got; shift 2
  got=$(curl -sS -m 10 -o "$shots/answer.html" -w '%{http_code}' "$@") || got=none
  echo "$name: $got"
  [[ $got == "$wanted" ]] || { echo "$name: expected $wanted" >&2; failed=1; }
}
expect page 200 "$url"
expect 'wrong code' 404 "${url%/*}/wrong"
expect 'bad link' 400 --data-urlencode 'link=hello' "$url"
expect 'good link' 200 --data-urlencode 'link=http://localhost:8099/manifest.json' "$url"
expect 'used again' 410 "$url"
still "$shots/confirm.png"

page home home -tab home; still "$shots/home.png"
page continue home -tab home -watched tt0099785; still "$shots/continue.png"
page resume title -film tt0099785 -watched tt0099785; still "$shots/resume.png"
page film title -film tt0099785; still "$shots/film.png"
page series title -series tt0944947; still "$shots/series.png"
page search search -tab search -search "home alone"; still "$shots/search.png"
page streams streams -play tt0099785 "${addon[@]}"; still "$shots/streams.png"
page player player -play tt0099785 "${addon[@]}" -autoplay YES; sleep 0.5; shoot "$shots/player.png"
page subtitles subtitles -play tt0099785 "${addon[@]}" -autoplay YES -captions en; shoot "$shots/subtitles.png"
page tracks tracks -play tt0099785 "${addon[@]}" -autoplay YES -tracklist YES; still "$shots/tracks.png"
page setup setup -setupDone NO; still "$shots/setup.png"
page choices choices -tab settings -choices YES; still "$shots/choices.png"
page pick player -pick tt0099785 -length 30 "${addon[@]}"; sleep 0.5; shoot "$shots/pick.png"
# Every clip is far too short for this film, so after three tries the list comes.
page tries streams -pick tt0099785 -length 6000 "${addon[@]}"; still "$shots/tries.png"

cp ~/Library/Logs/DiagnosticReports/BijouTV*.ips "$shots/" 2>/dev/null && { echo "The app crashed" >&2; failed=1; }
exit "$failed"
