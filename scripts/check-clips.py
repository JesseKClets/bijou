#!/usr/bin/env python3
"""Decodes each test clip and checks that every tone is in the right channel, and only there.

Usage: scripts/check-clips.py [clip folder]
"""
import array
import json
import math
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

FOLDER = Path(sys.argv[1] if len(sys.argv) > 1 else "App/TV/Clips")
CLIPS = {"dolby-digital.mkv": "ac3", "dolby-digital-plus.mkv": "eac3", "dts.mkv": "dts"}
CHANNELS = ["front left", "front right", "center", "subwoofer", "surround left", "surround right"]
LEAD, STEP, RATE = 4, 2, 48000


def level(samples, channel, start, end):
    """RMS in dB of one channel between two times."""
    part = samples[int(start * RATE) * 6 + channel:int(end * RATE) * 6:6]
    return 20 * math.log10(max(math.sqrt(sum(x * x for x in part) / len(part)), 1e-6))


def check(name, codec):
    path = str(FOLDER / name)
    info = json.loads(subprocess.run(
        ["ffprobe", "-v", "error", "-show_streams", "-show_format", "-of", "json", path],
        check=True, capture_output=True).stdout)
    audio = next(s for s in info["streams"] if s["codec_type"] == "audio")
    video = next(s for s in info["streams"] if s["codec_type"] == "video")
    errors = []
    for what, got, want in [("audio", audio["codec_name"], codec),
                            ("layout", audio["channel_layout"], "5.1(side)"),
                            ("rate", audio["sample_rate"], str(RATE)),
                            ("video", video["codec_name"], "h264")]:
        if got != want:
            errors.append(f"{what} is {got}, expected {want}")
    length = float(info["format"]["duration"])
    if abs(length - LEAD - STEP * 6) > 0.2:
        errors.append(f"length is {length}")

    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-map", "0:a", "-f", "f32le", "-"],
                         check=True, capture_output=True).stdout
    samples = array.array("f", raw[:len(raw) // 24 * 24])
    for channel, speaker in enumerate(CHANNELS):
        if level(samples, channel, 0.5, LEAD - 0.5) > -60:
            errors.append(f"{speaker} is not silent at the start")
    for slot, speaker in enumerate(CHANNELS):
        start = LEAD + slot * STEP
        levels = [level(samples, c, start + 0.3, start + STEP - 0.3) for c in range(6)]
        if levels[slot] < -20:
            errors.append(f"{speaker} tone is too quiet: {levels[slot]:.0f} dB")
        others = max(l for c, l in enumerate(levels) if c != slot)
        if others > levels[slot] - 30:
            errors.append(f"{speaker} tone leaks into another channel: {others:.0f} dB")
    return name, errors


with ThreadPoolExecutor() as pool:
    results = list(pool.map(lambda item: check(*item), CLIPS.items()))
for name, errors in results:
    print(f"{name}: {'ok' if not errors else '; '.join(errors)}")
sys.exit(any(errors for _, errors in results))
