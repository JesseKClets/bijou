#!/usr/bin/env bash
# Pairs once and takes a screenshot of each screen, in the simulator $SIM with the app installed.
# Usage: scripts/screenshots.sh <output folder> <clips folder> [screens, such as "home tracks"]
set -euo pipefail
shots=$1 clips=$2
# Nothing means all. A name that does not exist is an error, so a typo never looks like a passed check.
wanted=" ${3:-} "
all=" pairing player-controls player-scrub player-subtitles player-audio player-details $(grep -oE '^page [a-z]+' "$0" | cut -d' ' -f2 | tr '\n' ' ') "
for name in $wanted; do
  [[ $all == *" $name "* ]] || { echo "No screen called $name. There is:$all" >&2; exit 1; }
done
wants() { [[ -z ${wanted// /} || $wanted == *" $1 "* ]]; }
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
  [[ " $* " == *" -setupDone "* ]] || set -- -setupDone YES "$@"  # the setup would cover everything
  xcrun simctl terminate "$SIM" "$app" 2>/dev/null || true
  for _ in {1..40}; do running || break; sleep 0.25; done
  sleep 1  # the home screen notices a little later
  : > "$log"
  xcrun simctl launch --console-pty "$SIM" "$app" "$@" > "$log" 2>&1 &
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
# page <name> <screen> <still or shoot> <arguments>: a picture of it, at rest or while it plays. One try more if that screen does not come up.
page() {
  local name=$1 screen=$2 picture=$3 log; shift 3
  wants "$name" || return 0
  log="$shots/$name.txt"
  start "$log" "$@"
  if ! said "$log" "READY $screen" 25; then
    shoot "$shots/$name-failed.png" || true
    echo "$name: not visible, starting once more"
    start "$log" "$@"
    said "$log" "READY $screen" 25 || { echo "$name: FAILED" >&2; failed=1; return 0; }
  fi
  echo "$name: ready after ${SECONDS}s"
  [[ $picture == still ]] || sleep "$settle"  # lets the player draw
  "$picture" "$shots/$name.png"
}
failed=0
settle=0.5

# One real pairing: read the address, and send a link like a phone does.
pairing() {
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
}
if wants pairing; then pairing; fi

page home home still -tab home
page continue home still -tab home -watched tt0099785
# The first poster is selected after 2 seconds.
page scrolled scrolled still -tab home -watched tt0099785 -scrolled YES
page searched search still -tab search -search "iron man" -scrolled YES
page resume title still -film tt0099785 -watched tt0099785
page film title still -film tt0099785
page series title still -series tt0944947
page episodes title still -series tt0944947 -episodes tt0944947
page streams streams still -play tt0099785 "${addon[@]}"
page player player shoot -play tt0099785 "${addon[@]}" -autoplay YES
page subtitles subtitles shoot -play tt0099785 "${addon[@]}" -autoplay YES -captions en
# What the remote opens in the player. Each needs a moment after the film began.
for part in controls scrub subtitles audio details; do
  settle=3
  page "player-$part" player shoot -play tt0099785 "${addon[@]}" -autoplay YES -captions en -player "$part"
done
page episode player shoot -next tt0944947 -length 30 "${addon[@]}" -autoplay YES -captions en -player controls
settle=0.5
page search search still -tab search -search "home alone"
page setup setup still -setupDone NO
page choices choices still -tab settings -choices YES
page pick player shoot -pick tt0099785 -length 30 "${addon[@]}"
# Every clip is far too short for this film, so after three tries the list comes.
page tries streams still -pick tt0099785 -length 6000 "${addon[@]}"
# Measures a server with a known speed, and offers a smaller version.
page speed speed still -probe http://localhost:8099/slow
# The end of an episode.
page next next still -next tt0944947 -length 30 "${addon[@]}" -autoplay YES
page error error still -play tt0099785 "${addon[@]}" -autoplay YES -broken YES
page offer offer shoot -play tt0099785 "${addon[@]}" -autoplay YES -waits YES

cp ~/Library/Logs/DiagnosticReports/BijouTV*.ips "$shots/" 2>/dev/null && { echo "The app crashed" >&2; failed=1; }
exit "$failed"
