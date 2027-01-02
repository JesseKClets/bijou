# Working on Bijou

Bijou is a media app for Apple TV and iPhone. `PLAN.md` holds the plan, the decisions and the milestones. Read it before you start. On Jesse's server, read `PLAN.private.md` instead: it adds the home setup, and must never be committed or quoted in public. Work on the current milestone only, and stop at its gate until Jesse says go.

## Working rules

1. **Small steps.** One slice, one branch, one pull request.
2. **Fast tests first.** Logic goes in BijouCore, or PlayerRules for the player, and is tested on Linux. Test the real behavior, and include broken input.
3. **The simulator is not a gate.** It shows whether the screens open and look right, never whether something works on a real Apple TV.
4. **If CI fails twice for the same unclear reason, stop and explain.** Do not keep pushing guesses.
5. **Be honest about proof.** Always separate "builds", "tested" and "works on Jesse's Apple TV".
6. **No secrets** in code, fixtures, logs, screenshots or issues. Scrub links in recorded fixtures.
7. **Bundle fixes.** Each install costs Jesse time, so do not release after every tiny change.
8. **Write for Jesse.** Short messages, exact commands, one thing to test at a time.
9. **Pin dependencies** to exact versions. Update on purpose, in a separate pull request, and repeat the sound test when AetherEngine changes.
10. **Accessible by default:** VoiceOver labels, readable contrast, and respect Reduce Motion.

## How a part is made

1. **Plan:** a short list of what can break, and which test proves it.
2. **Compile early:** push as soon as the new types and screens exist, and keep writing meanwhile.
3. **Check:** at the first complete push, start the `tv` build, the `simulator` check and the reviews at the same time. Nothing waits for the build. Collect everything, and fix it in one push.
4. **Simulator:** the first round all screens, the second only the changed ones, and only if screens changed. Aim for at most 2 per part and under 4 minutes each. Never two at once.
5. **Release**, and give Jesse the link.
6. **Do not wait for him.** Start the next part in its own worktree, but do not release it before he has tested the last one. His bugs go first.

A temporary test never holds up a release when Jesse's TV can answer the question. Never hide a failed build behind a pipe: use `set -o pipefail`, or look at the exit code.

If a build fails, fix that first. With a question, pick the safest option, tell Jesse which one, and go on. Still ask first about anything that costs money, deletes something or changes the sound.

## Borders in the code

- `BijouCore/` decides, the app acts. The core has no UI, networking, clock, files or Apple-only frameworks, and builds on Linux. No force unwraps or crashes outside tests.
- `cli/` is the `bijou` command, a Swift executable on BijouCore.
- No Rust, except the separate watch party server in M7.
- `BijouPlayer/` is the player, in two parts. `PlayerRules` decides (scrubbing, buttons, previews, track names) and is tested on Linux. `BijouPlayer` is the only code that imports AetherEngine. Neither knows about add-ons, Home or Best pick: the app gives it a video, a title, a start position and preferred tracks.
- Add-on links can hold keys. They live in the Keychain, and only `AddonAddress.hidden` may be shown, printed or logged.
- The display name lives in `project.yml` as `APP_DISPLAY_NAME`, nowhere else.

## Style

Apple native and minimal. Standard SwiftUI for tvOS, system font, SF Symbols, system materials and the system focus effect. No custom focus rings, badges or brand color. Few words, few rows. Details are in `PLAN.md` under M2.

## Sound

The sound test passed on Jesse's Apple TV and receiver with v0.0.1. Never change how the sound works without asking him to test it on his receiver: the AetherEngine version, its load options, the audio session, or Apple's `AVPlayerViewController`. Our own player replaced that one, so the engine starts the audio session itself now (`nativeAudioSessionActivationEnabled`). The test stays in the app under Settings.

## Who may do what

- Claude Code leads, and is the only one that merges, tags and releases.
- Other agents work in their own branch and worktree, never in files someone else is changing.
- Never give add-on links, keys or certificates to any AI tool.
- **AGY review:** one per part, `scripts/agy-review.py <base> <branch>`. It gives `gemini-4-neon-high` the whole diff in a throwaway worktree, where it can read the rest of the code. It only reports, and whatever it changes is thrown away. Treat findings as leads.
  - The script stops AGY after 8 minutes of silence or 20 minutes in total, and tries once more. If silence ever stops it again, remove that limit and keep only the 20 minutes. AGY is the only reviewer. Only if it fails twice on a part that touches the player, sound or storage, a fresh subagent of Claude reviews the diff. Tell Jesse.
  - Small parts do not wait for it. Parts that touch the player, sound, storage or concurrency do.

## Commands

```sh
scripts/check-core.sh   # style, swift test and the bijou command, needs Swift 6.4
scripts/make-clips.sh && scripts/check-clips.py   # needs ffmpeg and the DejaVu fonts
```

The Apple TV app only builds on GitHub Actions (workflow `tv`). `gh workflow run simulator --ref <branch>` takes screenshots, and with `-f screens="home player-scrub"` only of those. `-f screens=remote` presses the real buttons of the remote instead: run it when the player, Back or the focus changes. `Bijou.xcodeproj` is generated from `project.yml`; never commit it. Swift package versions are pinned in `Package.resolved`, so update that file together with `project.yml`.

## Releasing

1. Raise `MARKETING_VERSION` in `project.yml` in a pull request, and merge it.
2. Start the `release` workflow by hand on `main`, or push the tag `v<version>`. It attaches the IPA that `tv` already built from exactly the same code (the same git tree), also if that was in the pull request. It never uses a build from a fork, and only builds if there is none.
