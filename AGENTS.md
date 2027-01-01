# Working on Bijou

Bijou is a media app for Apple TV and iPhone. `PLAN.md` holds the plan, the decisions and the milestones. Read it before you start. On Jesse's server, read `PLAN.private.md` instead: it adds the home setup, and must never be committed or quoted in public. Work on the current milestone only, and stop at its gate until Jesse says go.

## Working rules

1. **Small steps.** One slice, one branch, one pull request.
2. **Fast tests first.** Logic goes in the Rust core and is tested on Linux. Test the real behavior, and include broken input.
3. **The simulator is not a gate.** In PhoneCam, video tests in the simulator on GitHub were slow and failed for the wrong reasons. Use it only for screenshots of static screens in demo mode, started by hand, with a 15 minute limit.
4. **If CI fails twice for the same unclear reason, stop and explain.** Do not keep pushing guesses.
5. **Be honest about proof.** Always separate "builds", "tested" and "works on Jesse's Apple TV".
6. **No secrets** in code, fixtures, logs, screenshots or issues. Scrub links in recorded fixtures.
7. **Bundle fixes.** Each install costs Jesse time, so do not release after every tiny change.
8. **Write for Jesse.** Short messages, exact commands, one thing to test at a time.
9. **Pin dependencies** to exact versions. Update on purpose, in a separate pull request, and repeat the sound test when AetherEngine changes.
10. **Accessible by default:** VoiceOver labels, readable contrast, and respect Reduce Motion.

## Borders in the code

- `core/` decides and has no UI, networking, clock, files or Apple code. No `unwrap`, `expect` or `panic` outside tests.
- `Player/` is the only code that imports AetherEngine.
- The display name lives in `project.yml` as `APP_DISPLAY_NAME`, nowhere else.

## Who may do what

- Claude Code leads, and is the only one that merges, tags and releases.
- Other agents work in their own branch and worktree, never in files someone else is changing.
- Never give add-on links, keys or certificates to any AI tool.

## Commands

```sh
cargo fmt --all --check
cargo clippy --workspace --all-targets --locked -- -D warnings
cargo test --workspace --locked
scripts/make-clips.sh && scripts/check-clips.py   # needs ffmpeg and the DejaVu fonts
```

The Apple TV app only builds on GitHub Actions (workflow `tv`). `Bijou.xcodeproj` is generated from `project.yml`; never commit it. Swift package versions are pinned in `Package.resolved`, so update that file together with `project.yml`.

## Releasing

1. Raise `MARKETING_VERSION` in `project.yml` in a pull request, and merge it.
2. Wait for the `tv` build on `main`.
3. Start the `release` workflow by hand on `main`, or push the tag `v<version>`. It attaches the IPA that `tv` already built for that exact commit. It only builds if there is none.
