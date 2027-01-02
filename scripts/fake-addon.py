#!/usr/bin/env python3
"""A stream add-on on this computer that plays the test clips, for the simulator check.

Usage: scripts/fake-addon.py <clips folder> <port>
"""
import json
import re
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

CLIPS, PORT = Path(sys.argv[1]), int(sys.argv[2])
MANIFEST = {"id": "test", "version": "1.0.0", "name": "Test add-on", "types": ["movie", "series"],
            "resources": ["stream", "subtitles"], "idPrefixes": ["tt"], "catalogs": []}


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def do_GET(self):
        if self.path == "/manifest.json":
            return self.answer(json.dumps(MANIFEST).encode())
        if self.path.startswith("/stream/"):
            streams = [{"name": f"Test\n{clip.stem}", "title": f"{clip.name}\n{clip.stat().st_size // 1024} KB",
                        "url": f"http://localhost:{PORT}/{clip.name}"} for clip in sorted(CLIPS.glob("*.mkv"))]
            # Bijou must skip the first three, and go on after the fourth.
            streams += [{"name": name, "title": title, "url": f"http://localhost:{PORT}/missing/{n}.mkv"}
                        for n, (name, title) in enumerate([("[TB download] Test", "Home.Alone.1990.2160p.DDP5.1.mkv"),
                                                           ("[TB+] Test", "Home.Alone.1990.2160p.HDCAM.mkv"),
                                                           ("[TB+] Test", "Home.Alone.1990.ITALIAN.2160p.mkv"),
                                                           ("[TB+] Test", "Home.Alone.1990.2160p.DTS.mkv")])]
            # It plays, but only speaks Polish, and the name does not say so. Bijou must go on after this one too.
            streams.append({"name": "[TB+] Test", "title": "Home.Alone.1990.1080p.mkv",
                            "url": f"http://localhost:{PORT}/polish/dts.mkv"})
            return self.answer(json.dumps({"streams": streams}).encode())
        if self.path.startswith("/subtitles/"):
            files = [{"id": str(n), "lang": lang, "url": f"http://localhost:{PORT}/captions/{n}", "subtitleFileName": name}
                     for n, (lang, name) in enumerate([("eng", "Home.Alone.1990.1080p.BluRay.srt"),
                                                       ("eng", "Home.Alone.1990.DVDRip.srt"), ("dut", "home_alone.srt")])]
            return self.answer(json.dumps({"subtitles": files}).encode())
        if self.path.startswith("/captions/"):
            return self.answer(b"1\n00:00:00,500 --> 00:00:16,000\nThis is a <i>test</i> subtitle\nwith two lines\n", "text/plain")
        clip = CLIPS / Path(self.path).name
        if clip.suffix == ".mkv" and clip.is_file():
            data = clip.read_bytes()
            if self.path.startswith("/polish/"):
                data = data.replace(b"\x22\xb5\x9c\x83und", b"\x22\xb5\x9c\x83pol")
            return self.answer(data, "video/x-matroska")
        self.send_error(404)

    do_HEAD = do_GET

    def answer(self, data, kind="application/json"):
        size, wanted = len(data), re.fullmatch(r"bytes=(\d+)-(\d*)", self.headers.get("Range", ""))
        if wanted:
            first, last = int(wanted[1]), min(int(wanted[2] or size - 1), size - 1)
            if first > last:
                return self.send_error(416)
            data = data[first:last + 1]
            self.send_response(206)
            self.send_header("Content-Range", f"bytes {first}-{last}/{size}")
        else:
            self.send_response(200)
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(data)


ThreadingHTTPServer(("", PORT), Handler).serve_forever()
