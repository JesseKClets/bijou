#!/usr/bin/env python3
"""One AGY review of everything a branch changes, in a throwaway worktree. It only reports.

Usage: scripts/agy-review.py <base> <branch or commit> [output file]
Stops AGY after 8 minutes of silence or 20 minutes in total, and tries once more.
It thinks without showing anything, so if silence was the reason, the second try only has the 20 minutes.
"""
import json
import os
import queue
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

MODEL, SILENCE, TOTAL = "gemini-4-neon-high", 8 * 60, 20 * 60
PROMPT = """Review the change in review.diff. It belongs to this repository, a tvOS 17.4+ app (Swift 6 mode, Xcode 27).
Read any other file in this folder that you need, to check how the changed code is really used.
Only report. Do not change files, run commands or use the internet.
List concrete bugs that the change adds: file, line, what goes wrong and when. Worst first, at most 10.
Check each one against the code before you list it, and leave out style and guesses. If there are none, say: no bugs."""


def git(*words):
    return subprocess.run(["git", *words], check=True, capture_output=True, text=True).stdout


def attempt(folder, log, silence):
    """Returns the answer, or why there is none."""
    command = ["agy", "--model", MODEL, "--mode", "plan", "--sandbox", "--no-server", "--new-project",
               "--output-format", "stream-json", "-p", PROMPT]
    process = subprocess.Popen(command, cwd=folder, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                               stderr=subprocess.STDOUT, text=True, start_new_session=True)
    lines = queue.Queue()
    threading.Thread(target=lambda: [lines.put(line) for line in process.stdout] + [lines.put(None)], daemon=True).start()
    start, answer, problem = time.monotonic(), None, None
    try:
        while True:
            left = TOTAL - (time.monotonic() - start)
            try:
                line = lines.get(timeout=max(min(silence, left), 0.1))
            except queue.Empty:
                problem = "too long in total" if left <= silence else "too long silent"
                break
            if line is None:
                break
            log.write(f"{time.monotonic() - start:7.1f} {line}")
            log.flush()
            try:
                event = json.loads(line)
            except ValueError:
                continue
            if isinstance(event, dict) and event.get("event") == "result":
                result = event.get("result") or {}
                answer = (result.get("response") or "").strip() if result.get("status") == "SUCCESS" else None
        if not problem:
            process.wait(timeout=10)
    except subprocess.TimeoutExpired:
        pass
    finally:
        if process.poll() is None:
            os.killpg(process.pid, signal.SIGKILL)
            process.wait()
    return answer, problem or f"no answer, exit {process.poll()}", time.monotonic() - start


def main():
    base, head = sys.argv[1:3]
    out = Path(sys.argv[3] if len(sys.argv) > 3 else "agy-review.txt").resolve()
    folder = Path(tempfile.mkdtemp(prefix="bijou-review-"))
    git("worktree", "add", "--quiet", "--detach", str(folder / "code"), head)
    code = folder / "code"
    try:
        assert not (code / "PLAN.private.md").exists()
        diff = git("diff", f"{base}...{head}", "--", ".", ":!*.png")
        (code / "review.diff").write_text(diff)
        with open(f"{out}.log", "w") as log:
            silence = SILENCE
            for number in (1, 2):
                answer, problem, seconds = attempt(code, log, silence)
                if answer:
                    out.write_text(answer + "\n")
                    print(f"Try {number}: {seconds:.0f} s, {len(diff.splitlines())} lines of diff\n\n{answer}")
                    return 0
                print(f"Try {number} failed after {seconds:.0f} s: {problem}", flush=True)
                if problem == "too long silent":
                    silence = TOTAL
        return 1
    finally:
        # Whatever AGY changed goes away with it.
        subprocess.run(["git", "worktree", "remove", "--force", str(code)], check=False)
        shutil.rmtree(folder, ignore_errors=True)


sys.exit(main())
