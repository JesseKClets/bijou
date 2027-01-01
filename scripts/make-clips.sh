#!/usr/bin/env bash
# Makes the surround test clips: silence while the receiver locks on, then one tone per speaker.
# Usage: scripts/make-clips.sh [output folder]
set -euo pipefail

out=${1:-App/TV/Clips}
lead=4   # seconds of silence, receivers need a moment to recognize the signal
step=2   # seconds per speaker
font=${FONT:-/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf}
names=("FRONT LEFT" "FRONT RIGHT" "CENTER" "SUBWOOFER" "SURROUND LEFT" "SURROUND RIGHT")
tones=(440 550 660 50 770 880)   # same order as the channels in 5.1(side)
louds=(0.25 0.25 0.25 0.6 0.25 0.25)   # DTS lowers the subwoofer, and ears barely hear 50 Hz
total=$((lead + step * ${#names[@]}))
mkdir -p "$out"

audio=""
labels="drawtext=fontfile=$font:fontsize=90:fontcolor=white:x=(w-tw)/2:y=(h-th)/2:text='GET READY':enable='lt(t,$lead)'"
for i in "${!names[@]}"; do
  a=$((lead + i * step)) b=$((lead + (i + 1) * step))
  # Short fades, so the start and end of a tone do not click.
  audio+="${audio:+|}${louds[i]}*sin(2*PI*${tones[i]}*t)*between(t,$a,$b)*min(1,min(t-$a,$b-t)*40)"
  labels+=",drawtext=fontfile=$font:fontsize=150:fontcolor=white:x=(w-tw)/2:y=(h-th)/2:text='${names[i]}':enable='gte(t,$a)*lt(t,$b)'"
done

make_clip() {  # file, title, audio options
  local file=$1 title=$2; shift 2
  ffmpeg -hide_banner -loglevel error -y \
    -f lavfi -i "color=c=0x101820:s=1920x1080:r=24:d=$total" \
    -f lavfi -i "aevalsrc='$audio':c=5.1(side):s=48000:d=$total" \
    -vf "$labels,drawtext=fontfile=$font:fontsize=60:fontcolor=0xA0B0C0:x=(w-tw)/2:y=120:text='$title'" \
    -c:v libx264 -preset veryfast -threads 1 -pix_fmt yuv420p -g 48 "$@" "$out/$file"
}

# Independent, so all three at once.
make_clip dolby-digital.mkv      "Dolby Digital 5.1"      -c:a ac3 -b:a 448k & p1=$!
make_clip dolby-digital-plus.mkv "Dolby Digital Plus 5.1" -c:a eac3 -b:a 640k & p2=$!
make_clip dts.mkv                "DTS 5.1"                -c:a dca -strict -2 -b:a 1509k & p3=$!
wait "$p1"; wait "$p2"; wait "$p3"
ls -l "$out"
