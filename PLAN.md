# Bijou: a beautiful media app for Apple TV and iPhone

"Bijou" is a working name. Keep the display name in one place so it can change.

**For Claude Code:** you are the lead on this project. Read this whole file first. Then do **M0 and M1 only**, and stop at the gate at the end of M1. Every milestone ends with a gate where Jesse tests on real hardware. Never start the next milestone before he says so.

---

## 1. What we are building

Jesse has tried Stremio, VortX, Kodi, Orivio and others. They are ugly or unreliable, and most get surround sound wrong on his receiver. Bijou has to win on exactly two things: **it looks and feels great**, and **playback just works, with real 5.1**.

**In version 0.1**
- Add a Stremio-compatible add-on by scanning a QR code, never by typing on the TV
- Home with rows, search, title page with seasons and episodes
- A list of streams, and playback in our own player
- Subtitles, audio tracks, continue watching

**Not in version 0.1**
- Torrents. Only streams with a direct `http(s)` URL are played.
- Playing in Infuse or another app. Jesse does not want that.
- User accounts, cloud sync, Trakt, live TV, downloads

**Rules for content**
- Bijou ships with no stream sources. The user adds their own add-ons.
- Do not use Stremio's name or logo in the app name, icon or store text.

## 2. Jesse's setup

Left out of the public copy. On Jesse's server the full plan is in `PLAN.private.md`, which git ignores.

## 3. Decisions already made

Do not reopen these without a concrete reason. If one turns out wrong, stop and explain.

| Topic | Decision | Why |
| --- | --- | --- |
| Base | New native app, not a fork | The looks are the whole point |
| UI | SwiftUI, one codebase, separate layouts for TV and phone | Native focus, remote and animations |
| Order | Apple TV first, iPhone second | That is where the other apps fail |
| Player screen | Our own, in the Swift package `BijouPlayer` | One player for every file, with the controls people know from Apple's. Apple's `AVPlayerViewController` cannot show every format. |
| Engine | [AetherEngine](https://github.com/superuser404notfound/AetherEngine), pinned to an exact version | Plays MKV through Apple's player and keeps Dolby audio compressed |
| Style | Apple native and minimal, standard SwiftUI (see M2) | Jesse chose it on 1 January 2027 |
| Logic | A plain Swift package, **BijouCore** | Builds and tests on Linux, and needs no bridge. Rust is only for the watch party server in M7, a separate program. |
| Add-ons | Our own small client for the Stremio add-on protocol, in BijouCore | It is plain HTTP and JSON. `stremio-core` (MIT) is useful to read, but brings more than we need. |
| TorBox | Only through the add-on link at first | One login less |
| Project file | XcodeGen (`project.yml`) | No Mac, no `.xcodeproj` merge conflicts |
| Builds | GitHub Actions, runner label **`xcode-27`** | See below |
| Repo | Public | Free macOS build minutes, and atvloadly can follow releases. Never commit secrets or add-on links. |
| License | GPL-3.0, unless Jesse prefers another | Keeps copies open. Do not copy code from other apps without checking their license and telling him. |

**Build facts, checked 1 January 2027**
- AetherEngine 8.1.0 needs **Xcode 27 / Swift 6.4** and supports tvOS and iOS 17.4 and up.
- `macos-latest` still has Xcode 26 and will not do. There is no `macos-27` label.
- AetherEngine is LGPL-3.0 with an app store exception. FFmpeg comes as dynamic frameworks (LGPL). Read its `docs/licensing.md` and add a Licenses screen with the required texts.

## 4. Architecture

```
BijouCore/            Swift package. All the thinking, no UI, no networking, no Apple-only frameworks.
  Addons/             manifest, catalog, meta, stream, subtitles
  Streams/            parse names, rank, pick the best
  Library/            progress, continue watching, watched
  Theme/              theme.json model, validation, defaults
  Sync/               watch party rules (M7)
cli/                  `bijou` command for Linux, a Swift executable on BijouCore
server/               Watch party and sync server for Debian, in Rust (M7)
BijouPlayer/          Swift package with the player. PlayerRules decides and is tested on Linux, BijouPlayer is the only code that imports AetherEngine.
App/Shared/           view models, networking, image cache, pairing server
App/TV/               tvOS screens
App/Phone/            iPhone screens (M6)
fixtures/             recorded, scrubbed JSON for tests and demo mode
design/               chosen designs and design notes
project.yml
PLAN.md  AGENTS.md  CLAUDE.md
```

### Who thinks and who does
**BijouCore decides, the app acts.** The core never opens a connection, reads a clock or writes a file itself:

1. The app asks: "the user opened this title".
2. BijouCore answers with the requests to make.
3. The app makes them with `URLSession` and hands the responses back.
4. BijouCore returns what to show.

This keeps the core easy to test on Linux, without a Mac or a network.

- Plain values in and out. Call it off the main thread when there is much to do.
- No crash may come from the core: errors are values, and no force unwraps outside tests.
- Video, animation, focus and images stay in the app.

### The `bijou` command
A small Swift command on the same core, for example `bijou streams <manifest-url> tt1254207`. Jesse can tinker with ranking rules on his PC in seconds, without building the app. It must hide keys in its output.

### Add-on client
- `GET {base}/manifest.json`, then `/{resource}/{type}/{id}.json`, and with extras `/{resource}/{type}/{id}/{name=value&...}.json`
- Resources: `catalog`, `meta`, `stream`, `subtitles`. An episode ID looks like `tt0944947:1:2`.
- Respect `types`, `idPrefixes` and per-resource rules in the manifest. Support `search`, `skip` and `genre`.
- Use Cinemeta (`https://v3-cinemeta.strem.io/manifest.json`) for titles and posters by default.
- Ask all add-ons in parallel with a timeout each. Show results as they arrive. One broken add-on must never block a screen.
- Decode leniently: a strange field loses that field or item, never the whole list.
- **Clean up pasted links.** Turn `stremio://` into `https://`, trim spaces, turn `/configure` into `/manifest.json`, and percent-encode characters such as `|`. Another app failed on exactly such a link. Write tests for these.

### Streams
- Play items with an `http(s)` `url`. Hide items that only have `infoHash`.
- Honor `behaviorHints`, including `bingeGroup`, `filename`, `videoSize` and proxy headers.
- Links expire. **Never store a stream URL for resume.** Store title, position, add-on, `bingeGroup` and filename, then ask the add-on again and match.
- Parse resolution, HDR, audio format, channels, size and language from the name and filename.

### Pairing with a QR code
1. The TV runs a small HTTP server on the local network and shows a QR code with a one-time code in the address.
2. The phone page has one big paste field. The TV fetches the manifest, shows name and logo, and asks for confirmation.
3. The code works once and expires after 10 minutes. The server only runs while this screen is open.

Add-on links can contain a TorBox key. Store them in the Keychain, and never log them or show them in full. The page is plain HTTP on the home network, so say that in the README.

### Storage
tvOS may delete cached files and limits persistent storage. Keep progress and settings small, treat images and JSON as disposable, and let the app recover from an empty start without crashing.

### Theme file, for tinkering
- `theme.json` only controls poster size, row order, hidden rows and an optional accent color.
- The app has a built-in default and can load a file from an address on the home network, such as the Debian server.
- Validate every field. On an error, use the last good theme and show a short message. **A bad theme must never make the app unusable.**
- Ship a JSON schema and a commented example.

## 5. Milestones

### M0: Foundation
- [x] Repo, `AGENTS.md` (section 7), and a `CLAUDE.md` containing only `@AGENTS.md`
- [x] `project.yml` with a tvOS app target, and the BijouCore package with one test
- [x] Workflow **core**: `swift test`, a style check and the `bijou` command on Ubuntu for every push, with caching. Target: under 2 minutes.
- [x] Workflow **tv**: builds an unsigned Release IPA on `xcode-27`, and caches the Swift packages and compiled code. Skip it when only docs, `cli` or `server` change.
- [x] Workflow **release**: the version lives in `project.yml`. On a version tag, or started by hand, attach the `Bijou-tvOS.ipa` that **tv** already built for that exact commit to a GitHub release. Build only if there is none.

**Done when:** an IPA downloads from GitHub and contains a tvOS binary for arm64.

### M1: Sound test. Everything depends on this.
A plain, ugly app with big buttons. It does not use BijouCore, so nothing else can get in the way. Each button plays a bundled test clip through AetherEngine.

Make the clips in CI with ffmpeg so no copyrighted material is needed. Each clip starts with 4 seconds of silence, because receivers need time to lock on. Then 12 seconds: one tone per speaker, one after the other, with the speaker name on screen, in an MKV with H.264 video. These encoders were checked and work:

| Clip | Options |
| --- | --- |
| Dolby Digital 5.1 | `-c:a ac3 -b:a 448k` |
| Dolby Digital Plus 5.1 | `-c:a eac3 -b:a 640k` |
| DTS 5.1 | `-c:a dca -strict -2 -b:a 1509k`, layout `5.1(side)` |

Also show on screen: the engine's route, audio codec, channel count, and the output route tvOS reports.

**Test A, the normal way.** Default engine options, no changes to the Apple TV or the splitter. The engine copies Dolby Digital and Dolby Digital Plus, and converts DTS to Dolby Digital Plus. tvOS should turn that into Dolby Digital when Audio Format is set to Dolby Digital 5.1.

**Test B, only if A fails.** AetherEngine can send Dolby Digital and DTS untouched, hidden inside stereo PCM: `LoadOptions.audioBitstreamPassthroughCodecs = [.ac3, .dts]`. It is experimental. Here tvOS must **not** re-encode, so Change Format has to be off for this test. Continuous Audio Connection has to be off too, if it is there.
> Put this behind a separate screen with a clear warning: **turn the Yamaha's volume all the way down first.** If the receiver does not recognize the signal, it plays as loud noise. Do not include Dolby Digital Plus, this receiver cannot decode it.

**Gate.** Jesse reports for each clip: what the Yamaha shows (Dolby Digital, DTS, PCM, Pro Logic), and whether each tone comes from the right speaker. Also ask for the Apple TV model, tvOS version and current Audio Format setting.
- A works: continue with the default options.
- Only B works: make it a setting, and plan around its limits.
- Neither works: stop. Rethink the player before building anything else.

### M2: Style and the first home screen
The style is chosen: **Apple native and minimal**. No design directions to compare.
- Standard SwiftUI for tvOS: a `TabView` top bar (Home, Films, Series, Search, Settings), `NavigationStack`, system buttons and lists.
- System font, SF Symbols, system materials, and Liquid Glass where available. The system focus effect, no custom focus rings.
- Home: large poster rows, Continue Watching first. Title and time left only under the focused poster.
- Few words, few rows, no badges, no brand color.
- Player: first Apple's `AVPlayerViewController`, and since v0.0.20 our own, see M4. A small label with the sound format, like "Dolby 5.1".

To build:
- [x] The top bar and a real home screen with Cinemeta titles and posters. This needs the manifest and catalog part of the add-on client, so that part moves here from M3.
- [x] Short `design/` notes with the choices above
- [x] App icon as a layered tvOS image stack, plus a Top Shelf image

**Gate.** Jesse looks at the first real home screen on his Apple TV.

### M3: Version 0.1
Build one part at a time. Each ends in a release, and then **stop until Jesse has tried it on his TV**:
1. Add-ons: the add-on rules in BijouCore with fixtures and tests, the `bijou` command, and pairing by QR code
2. Title page, with seasons and episodes
3. Stream list and player: play, pause, seek, back. Repeat the sound test here, because `AVPlayerViewController` starts the sound differently than the sound test.
4. Resume and continue watching
5. Search: films and series in one place, results while typing, from every add-on that supports it. Apple's own search screen, so dictation and the iPhone keyboard work.

**Done when** Jesse can go from a fresh install to watching an episode without help, close the app, and resume at the right spot.

### M4: Make it feel great
- Subtitles (choice) and audio track choice, remembered per series. Our own "Subtitles" and "Audio" buttons, Audio only with more than one track, with names like "English - Dolby Digital 5.1 (Default)", and our own subtitle view.  Moved ahead of search, as v0.0.9.
- Subtitle delay, in half seconds under Subtitles, for this video only. The size follows the Apple TV's own subtitle settings.
- **Best pick**, v0.0.11. All rules are in BijouCore, tested with messy names. It decides which version is picked, never how it is played.
  - Setup, once, and later under Settings: highest quality, TV or receiver, speakers, language. Only under Settings: file size. Good defaults, so it can be skipped.
  - Play picks and starts. Holding Play, or "Other Versions", opens the full list.
  - Never by itself: what the debrid service does not have ready, cinema recordings, 3D, samples, and versions dubbed in another language. Names often hide that, so a picked version whose sound tracks are all in another language is skipped too. If there is nothing else, it plays and says so. English is always fine, because nearly everything is made in it.
  - A file with more languages starts in the user's own, then English, and otherwise as the file says. What the user picked under Audio for that film or series goes first.
  - Version in the player shows which version plays: poster, plot, size, picture, sound and the name from the add-on.
  - TV or two speakers: resolution first. 5.1: 5.1 before resolution, and 7.1 only if there is no 5.1, because a 5.1 receiver can lose the surrounds. 7.1 / Atmos: those first, then 5.1, then resolution. A tie keeps the add-on's order.
  - Nothing fits: the closest, with a few words about why.
  - A failed stream or a short waiting clip: the next one. After 3 tries, the list.
  - Resuming uses the same version, and the next episode the same release if possible. Only codes made from the names are saved.
  - Slow add-ons get 5 seconds if there is something to play already.
- **Speed**, v0.0.13. Measured from the stream's own server, at most 3 seconds the first time, and after that from normal playback. Only the speed is saved. A version may need 60% of it at most, and an unknown size ranks lower. If a film keeps stopping to load: offer "Play a Smaller Version" at the same spot, and never switch by itself.
- Next episode: a button during the last part, and it never starts by itself.
- **Our own player**, v0.0.20, for every file and without a setting.
  - Swiping makes big jumps. A finger around the ring of the remote goes about 2 minutes per turn. Click plays from there, Back cancels, left and right skip 10 seconds.
  - A preview above the bar, always the nearest one there is, without waiting. The film goes first: the engine only makes previews while the connection has nothing else to do. For this film only, at most 160 MB on disk and 32 MB in memory.
  - Title at the bottom left, Subtitles and Audio at the bottom right, Version with Start Over below the bar. Hidden after 4 seconds. Subtitles move up when something would cover them.
  - Skip intro: later.
- Smooth scrubbing with the remote, readable error messages with a retry
- Loading without jumps: placeholders with the final size

### M5: Theme file
As described in section 4, with a small Docker or `python3 -m http.server` example for the Debian server.

### M6: iPhone version
Same core and player, its own layouts. Reuse the signing steps from PhoneCam.

### M7: Watch party
Watching the same film together from different houses.
- A small Rust server in Docker on the Debian machine. It passes on play, pause, position and buffering. **No video goes through it.**
- Rooms with a short code, which expire. Everyone uses their own add-on link, and links are never shared through the room.
- Everyone should play the same file, matched by filename and size. Otherwise, allow a manual time shift.
- Reach it from outside through something like Tailscale, not an open router port.
- Aim for about half a second of sync. Correct small drift gently, and jump only for large differences.
- Apple's SharePlay probably needs a paid developer account, so do not depend on it.

Prepare for this from M3 on: the `Player` wrapper takes play, pause and seek commands from any source, and reports position and buffering. Nothing else is needed early.

### Later, only if Jesse asks
Sync between devices through the same server, Trakt, browsing the TorBox library directly, Top Shelf with continue watching.

## 6. Who does what

| Who | Role |
| --- | --- |
| **Claude Code** | Lead. Architecture, code, tests, CI, releases. The only one that merges. |
| **AGY (Antigravity CLI, Google AI Pro)** | Second pair of eyes from a different model family |
| **Jesse** | Taste, real hardware, final say |

**Use AGY for**
- Reviewing a finished diff before each release, read-only
- A self-contained core module with a clear spec, such as the stream name parser, in its own git worktree and branch
- Extra test cases and odd input data
- Images: icon, Top Shelf and background drafts
- Screen recordings of bugs, which Jesse can upload to Gemini himself

**How to call it.** One review per part with `scripts/agy-review.py`. The rules are in `AGENTS.md`.

**Rules**
- One agent per part of the code at a time. Never two agents in the same files.
- AGY never merges, tags or releases.
- Treat its review as leads, not facts. Reproduce a finding before fixing it.
- Never pass add-on links, keys or certificates to any AI tool.
- If AGY is out of quota or missing, carry on without it.

## 7. Working rules (also put these in `AGENTS.md`)

Keep `AGENTS.md` well under 24,000 bytes, AGY cuts off anything longer.

1. **Small steps.** One slice, one branch, one pull request.
2. **Fast tests first.** Logic goes in BijouCore and is tested on Linux. Test the real behavior, and include broken input.
3. **The simulator is not a gate.** It shows whether the screens open and look right, never whether something works on a real Apple TV.
4. **If CI fails twice for the same unclear reason, stop and explain.** Do not keep pushing guesses.
5. **Be honest about proof.** Always separate "builds", "tested" and "works on Jesse's Apple TV".
6. **No secrets** in code, fixtures, logs, screenshots or issues. Scrub links in recorded fixtures.
7. **Bundle fixes.** Each install costs Jesse time, so do not release after every tiny change.
8. **Write for Jesse.** Short messages, exact commands, one thing to test at a time.
9. **Pin dependencies** to exact versions. Update on purpose, in a separate pull request, and repeat the sound test when AetherEngine changes.
10. **Accessible by default:** VoiceOver labels, readable contrast, and respect Reduce Motion.

## 8. Risks

| Risk | What we do |
| --- | --- |
| 5.1 fails on the old receiver | M1 comes first |
| AetherEngine is largely one person's project and moves fast | Pin it, and keep it behind the `Player` wrapper so it can be replaced |
| A new tvOS version breaks atvloadly | Jesse keeps automatic tvOS updates off |
| Add-ons return messy data | Lenient decoding and real fixtures |
| Scope grows | Anything not listed in the current milestone goes to "Later" |

## 9. Useful links
- AetherEngine: [docs](https://aetherengine.superuser404.de), [host guide](https://github.com/superuser404notfound/AetherEngine/blob/main/docs/guide.md) (read "tvOS host setup"), [formats](https://github.com/superuser404notfound/AetherEngine/blob/main/docs/formats.md) (read "Audio bridge modes" and "Bitstream passthrough"), `Examples/MinimalPlayer`
- Add-on protocol: [Stremio add-on SDK](https://github.com/Stremio/stremio-addon-sdk/tree/master/docs)
- [Swift on Linux](https://www.swift.org/install/linux/)
- Installing: [atvloadly](https://github.com/bitxeno/atvloadly)
- Earlier project with the same build and signing approach: [PhoneCam](https://github.com/JesseKClets/phonecam)
