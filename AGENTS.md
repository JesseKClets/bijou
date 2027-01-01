# Working on Bijou

Bijou is a media app for Apple TV and iPhone. `PLAN.md` holds the plan, the decisions and the milestones. Read it before you start. On Jesse's server, read `PLAN.private.md` instead: it adds the home setup, and must never be committed or quoted in public. Work on the current milestone only, and stop at its gate until Jesse says go.

## Working rules

1. **Small steps.** One slice, one branch, one pull request.
2. **Fast tests first.** Logic goes in BijouCore and is tested on Linux. Test the real behavior, and include broken input.
3. **The simulator is not a gate.** In PhoneCam, video tests in the simulator on GitHub were slow and failed for the wrong reasons. Use it only for screenshots of static screens in demo mode, started by hand, with a 15 minute limit.
4. **If CI fails twice for the same unclear reason, stop and explain.** Do not keep pushing guesses.
5. **Be honest about proof.** Always separate "builds", "tested" and "works on Jesse's Apple TV".
6. **No secrets** in code, fixtures, logs, screenshots or issues. Scrub links in recorded fixtures.
7. **Bundle fixes.** Each install costs Jesse time, so do not release after every tiny change.
8. **Write for Jesse.** Short messages, exact commands, one thing to test at a time.
9. **Pin dependencies** to exact versions. Update on purpose, in a separate pull request, and repeat the sound test when AetherEngine changes.
10. **Accessible by default:** VoiceOver labels, readable contrast, and respect Reduce Motion.

## Borders in the code

- `BijouCore/` decides, the app acts. The core has no UI, networking, clock, files or Apple-only frameworks, and builds on Linux. No force unwraps or crashes outside tests.
- `cli/` is the `bijou` command, a Swift executable on BijouCore.
- No Rust, except the separate watch party server in M7.
- `Player/` is the only code that imports AetherEngine.
- Add-on links can hold keys. They live in the Keychain, and only `AddonAddress.hidden` may be shown, printed or logged.
- The display name lives in `project.yml` as `APP_DISPLAY_NAME`, nowhere else.

## Style

Apple native and minimal. Standard SwiftUI for tvOS, system font, SF Symbols, system materials and the system focus effect. No custom focus rings, badges or brand color. Few words, few rows. Details are in `PLAN.md` under M2.

## Sound

The sound test passed on Jesse's Apple TV and receiver with v0.0.1. Do not change how the sound works without asking him to test again: the AetherEngine version, its load options, the audio session, or the move to `AVPlayerViewController`. The test stays in the app under Settings.

## Who may do what

- Claude Code leads, and is the only one that merges, tags and releases.
- Other agents work in their own branch and worktree, never in files someone else is changing.
- Never give add-on links, keys or certificates to any AI tool.
- AGY reviews: one file per `agy -p` call, tell it to use no tools, 5 minutes per file. Check the output, not the exit code.

## Commands

```sh
scripts/check-core.sh   # style, swift test and the bijou command, needs Swift 6.4
scripts/make-clips.sh && scripts/check-clips.py   # needs ffmpeg and the DejaVu fonts
```

The Apple TV app only builds on GitHub Actions (workflow `tv`). `Bijou.xcodeproj` is generated from `project.yml`; never commit it. Swift package versions are pinned in `Package.resolved`, so update that file together with `project.yml`.

## Releasing

1. Raise `MARKETING_VERSION` in `project.yml` in a pull request, and merge it.
2. Wait for the `tv` build on `main`.
3. Start the `release` workflow by hand on `main`, or push the tag `v<version>`. It attaches the IPA that `tv` already built for that exact commit. It only builds if there is none.
