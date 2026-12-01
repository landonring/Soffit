<p align="center">
  <img src="Resources/icon-1024.png" alt="Soffit icon" width="144">
</p>

# Soffit

<p align="center">
  <a href="https://github.com/landonring/Soffit/releases/latest"><img src="https://img.shields.io/github/v/release/landonring/Soffit?style=for-the-badge&color=2ea44f" alt="Download the latest release"></a>
  <img src="https://img.shields.io/badge/platform-macOS%2014%2B-1f6feb?style=for-the-badge" alt="macOS 14 or later">
  <img src="https://img.shields.io/badge/binary-universal%20arm64%20%2B%20x86__64-8b949e?style=for-the-badge" alt="Universal binary">
  <img src="https://img.shields.io/badge/dependencies-none-brightgreen?style=for-the-badge" alt="No dependencies">
  <img src="https://img.shields.io/badge/price-%240%20forever-2ea44f?style=for-the-badge" alt="Free, no trial and no Pro tier">
  <img src="https://img.shields.io/badge/licence-source--available-8b949e?style=for-the-badge" alt="Source-available, no redistribution">
</p>

<p align="center">
  <b>The top of your screen, but useful.</b><br>
  A Dynamic Island-style notch with two sides of live widgets, Spotify and Apple Music playback with synced lyrics, audiobook transport, and a settings app that makes it yours.
</p>

<p align="center">
  <img src="docs/notch-player.png" alt="The notch open as a music player with lyrics" width="860">
</p>

---

## What it is

Your Mac's menu bar is 25 points of unused space. Soffit turns the middle of it into a notch: a black pill that opens into two wings when your pointer arrives, or into a full music player when something is playing.

On a Mac with a real notch it measures the cutout and sits exactly against it. On a Mac without one — an iMac, a Mac mini, an older notebook — it draws a pill at the top centre that behaves the same way, with an adjustable width and height.

> Slide the pointer to the top of the screen. A black pill becomes a bar with your calendar on the left and the track that is playing on the right. Click the artwork and the whole notch becomes the player, with the lyric line highlighted as it is sung.

No dependencies, no account, no analytics — and no price. It is a 6.7 MB universal app built with Swift and SwiftUI, with its whole source in this repository — readable and changeable, but not redistributable — and no trial clock, no licence key and no Pro tier. It installs from a terminal one-liner and keeps every setting in your own Application Support folder.

<p align="center">
  <b>Free forever.</b> Everything below is included — see <a href="#free-and-that-is-the-whole-point">what the paid notch apps charge instead</a>.<br>
  <sub>Formerly Notchy — that name belongs to a paid notch app now. A soffit is the underside of an overhang: the strip of screen a notch takes.</sub>
</p>

---

## Features

**Two sides and a middle, fifteen widgets.** Default mode is a left side and a right side either side of the notch, plus the island itself: one widget can live in the middle, and it starts as the clock. Each side holds up to three widgets, dragged in from the library in Settings:

| Side widgets | What it shows |
| --- | --- |
| **Calendar** | Today's count, the next event, whether it is happening now |
| **Reminders** | What is due, tick it off from the notch |
| **Weather** | Current temperature, conditions, high and low, from Open-Meteo |
| **Now Playing** | Artwork, title, artist, progress; click to open the player |
| **Audiobook** | Transport for Apple Books, plus progress when the system reports it |
| **Quick Note** | A scratchpad that saves as you type |
| **Clipboard** | Recent copies you can pin, search and put back on the clipboard |
| **Clock** | Time and date |

| Tile widgets | What it shows |
| --- | --- |
| **Battery** | Charge, charging state, time remaining, health |
| **System** | CPU load, memory pressure, network throughput |
| **Timers** | Countdown chips that also tick in the collapsed pill; click to open the ruler and set any length |
| **Focus** | Runs your own "Toggle Focus" Shortcut |
| **Shortcuts** | Your first pinned Shortcut, one click to run |
| **Visualiser** | A live bar visualiser for whatever is playing |
| **Keep Awake** | Holds a power assertion so the Mac will not idle sleep; click to pick 5, 10, 20, 40 or 60 minutes, a custom length, or until you turn it off, and it shows the countdown |

**One size, and it wraps.** Every widget is exactly the same 140 × 84 tile — no mix of narrow chips and wide cards. A wing fits as many as its width allows; whatever doesn't fit wraps onto a second (or third) row, centred, and the wings grow taller instead of wider. The Wings height setting is a minimum now: the panel takes whichever is larger, the setting or what the rows need.

**Keep awake, three ways.** The Keep Awake widget opens a menu of 5, 10, 20, 40 or 60 minutes, a Custom… entry for any length from 1 to 1440 minutes, or until you turn it off, and counts the time down while it holds; the menu bar has a Keep Awake submenu with the same choices, and Settings → Behaviour has the same switch plus the same duration menu. It uses `IOPMAssertionCreateWithName` with `PreventUserIdleSystemSleep`, so the system stays up while the display may still turn off, the timer releases the assertion on its own, and quitting Soffit releases it immediately.

**The player.** Spotify and Apple Music, read through their own scripting interfaces, so artwork, position and transport all work. Position is interpolated locally between samples, which is why the scrubber moves smoothly instead of stepping once a second.

**Lyrics.** Synced lyrics from LRCLIB, matched on artist, title and duration, parsed from LRC into timed lines, with the current line highlighted and the rest faded above and below. Click any line and playback jumps to that moment, and the current line follows along as the song moves. Word-level timing is parsed when the record has it. Instrumental tracks say so. Everything is cached, so a track you have played before loads instantly and offline.

**Audiobooks.** Apple Books is not scriptable, and since macOS 15.4 the system Now Playing service no longer answers third-party apps, so Soffit cannot read a Books title or chapter. What it can do is drive the transport that Books listens to: the audiobook widget has play/pause and previous/next, and the player switches to 30-second skips whenever the source reports itself as an audiobook.

**Liquid, not bouncy.** The window itself is animated with a real spring (response 0.38 s, damping 0.74 by default), so the island grows out of the notch instead of fading in over it. Corner radii, width and height are all in the same motion. Everything honours Reduce Motion, and all timers stop when the notch is closed.

**Black, like the island.** The surface is solid black by default, with a whisper of top sheen, so artwork, type and the accent waveform carry the colour instead of a translucent panel. If you would rather see your wallpaper through it, Appearance → Background switches the island to liquid glass: a live backdrop blur with a dark scrim, driven by one **Glass** slider that runs from clear (you see straight through, with only a bright lens line along the rim) to heavy frost. Content sits directly on it, separated by hairline rules, and the compact state is a true capsule: artwork on the left, time and the animated waveform on the right. A soft cast shadow keeps it attached to the menu bar.

**Customisation.** A separate settings app, laid out like System Settings, with a live notch preview that reacts as you drag:

- **Widgets** — drag between left and right, reorder, remove; the library explains each one
- **Appearance** — six accent presets, black or liquid glass background, corner radius, shadow, edge glow, grain, notch and player dimensions
- **Behaviour** — open on hover (only when the pointer is on the notch itself) or click, close delay, music focus, hide in full screen, launch at login, HUD
- **Motion** — spring response and damping, Reduce Motion override, lyrics and visualiser toggles
- **Permissions** — what is granted, what is not, and a button to the right pane
- **Presets** — save, apply, delete, export and import as JSON
- **About** — shortcuts and where your data lives

---

## Free, and that is the whole point

The notch has become a paid category. The best-known apps sell a licence for $5 to $25, and a few add a monthly plan on top of that. Soffit doesn't: its full source is in this repository, every feature is included, and there is no trial countdown, no licence key, no account and no “Pro” tier holding anything back.

### What the others charge

Prices checked in December 2026 — they move, and each developer's own page is the source of truth.

| App | Price | Free trial | Source | Runs on a Mac without a notch |
| --- | --- | --- | --- | --- |
| **Soffit** | **$0, with nothing above it** | Not needed | Public, all of it | Yes — it draws the pill itself |
| [Boring Notch](https://github.com/TheBoredTeam/boring.notch) | Free | — | GPL-3.0 | Not stated |
| Notchy | $24.99 once | 7 days | Closed | Yes |
| [NotchNook](https://lo.cafe/notchnook) | $15 Classic, $19 Pro, or $2–$3 a month | 48 hours | Closed | Yes |
| Alcove | $12.99–$14.99 once | 72 hours | Closed | Yes |
| [Islet](https://getislet.com/) | $7.99 once | 3 days | Closed | No — needs the cutout |
| [Droppy](https://getdroppy.app/) | $9.99 once | 3 days | Closed | Yes |
| DynamicLake Pro | $13.99 once | See its site | Closed | Yes |
| [Cornice](https://www.getcornice.app/) | $12 at launch, $19 after | 3 days | Closed | Not stated |
| Atoll, NotchDrop, Notchmeister, MewNotch | Free | — | Open source | Mixed |

A lifetime NotchNook Pro licence is $19, Alcove sits around $13, and Notchy is $24.99. Soffit is the same idea — a black island that opens into widgets and a music player — for nothing, with the source to prove it.

### What $0 gets you here

Nothing in this app is a teaser for a paid version:

- **The player, whole.** Spotify and Apple Music, a scrubber that moves between samples, and synced lyrics you can click to seek. Lyrics are one of the things NotchNook keeps for its Pro tier; here they are the default.
- **All fifteen widgets**, both layouts — two wings, or a widget in the notch itself, or both.
- **The timer ruler**, the countdown ticking in the collapsed pill, keep awake with 5, 10, 20, 40 or 60 minutes and a custom length, clipboard history, the file shelf, calendar, reminders, weather, quick notes, battery, system load, focus and shortcuts.
- **The settings app**, with accent presets, a live preview and layouts you can export and import as JSON.
- **No account and no analytics.** This is not the free tier of a cloud service — there is no cloud.

### The other free option

[Boring Notch](https://github.com/TheBoredTeam/boring.notch) is the other serious free app, and it is a good one: GPL-3.0, a large community, and a sharp focus on media and system HUDs. Soffit also publishes its source, under a no-redistribution licence rather than GPL-3.0, draws its own pill on Macs that have no notch, and puts the emphasis on the two-wing widget layout rather than HUD replacements. Pick whichever shape you want the notch to be.

### The catch

There isn't one, but here is the honest shape of it: Soffit is a personal project, not a company. Updates arrive when they arrive, there is no support inbox, and without a Developer ID the build is signed with a free certificate rather than notarized. If a paid notch app earns its $25 for you — onboarding, a support address, a notarized download — buy that one. It is a fair deal for a tool you use every day.

What you get here instead is the thing a paid app cannot give you: the source. Read it, change the widget set, strip it down to a clock and run that yourself — the licence asks only that you do not hand your copy to anyone else.

If you want to say thanks, [star the repo](https://github.com/landonring/Soffit) or send a reproducible bug — that is worth more than a donation.

---

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/landonring/Soffit/main/install.sh | bash
```

That's the whole install. It puts `Soffit.app` in `/Applications` (or `~/Applications` if that is not writable), clears the quarantine flag and opens it. There is no disk image to mount and no Homebrew formula.

### Upgrading from Notchy

Soffit is the same app under a new bundle identifier. On first launch it takes over `~/Library/Application Support/Notchy`, moving your widgets, notes, artwork and lyrics to the new folder, so nothing needs re-entering. macOS sees a new bundle identifier as a new app, though, so Automation, Calendars, Reminders and Location each need one more grant — and delete the old `Notchy.app` before installing this one.

### What the script does, so there are no surprises

1. Downloads `Soffit-2.0.0.zip` from the latest release.
2. Downloads `SHA256SUMS` next to it and refuses to continue if the zip's hash does not match, or if there is no checksum to compare against.
3. Unpacks with `ditto` and verifies the code signature. A build signed with a free Apple Development certificate verifies differently from a Developer ID build, so a failed verification is a warning, not a stop.
4. Quits any running copy, replaces the app, removes the quarantine flag and opens it.

Uninstall and update use the same script:

```bash
# update
curl -fsSL https://raw.githubusercontent.com/landonring/Soffit/main/install.sh | bash

# uninstall (keeps your settings)
curl -fsSL https://raw.githubusercontent.com/landonring/Soffit/main/install.sh | bash -s -- --uninstall

# uninstall and delete settings and caches
curl -fsSL https://raw.githubusercontent.com/landonring/Soffit/main/install.sh | bash -s -- --uninstall --purge
```

### Updating

There is no background updater. Run the install line again whenever you want the newest build; version, settings and presets survive.

### Uninstalling

Use `--uninstall` above. Dragging the app to the Trash leaves the login item registered and your settings on disk.

### Why there's no `.dmg`

A downloaded disk image carries a quarantine flag, and Gatekeeper blocks it on every Mac except the one that built it unless the app is notarized with a paid Developer ID. A `curl` install never gets that flag, so this app installs without one. If you end up with a copy that was flagged anyway:

```bash
xattr -dr com.apple.quarantine /Applications/Soffit.app
```

---

## Your first run

1. The notch appears at the top centre of the screen. Nothing else opens yet.
2. Move the pointer onto it. The wings slide out; the accent glow follows the light.
3. Open **Settings → Permissions** and press **Allow** beside Spotify or Music. That sends one harmless “what’s playing” event, and macOS only then shows its Automation prompt and lists Soffit under System Settings. The player has to be running, and Soffit has to be started normally (Finder, Dock or Login Items) — macOS refuses Automation grants to an app launched from a terminal.
4. Click the calendar widget to grant **Calendars**, or open **Settings → Permissions** and use the buttons there.

   <img src="docs/settings-permissions.png" alt="Permissions pane" width="620">

5. Open Settings → Widgets and drag a third widget onto a side, or replace one you do not want.
6. Play something. The right wing shows artwork and progress; click it to open the player with lyrics. The grid button in the player's corner takes you back to the widgets without stopping the music.
7. Press `⌥⌘N` any time to open or close the notch without the mouse.

---

## A look around

| | |
| --- | --- |
| <img src="docs/notch-collapsed.png" alt="Collapsed notch" width="420"> | <img src="docs/notch-wings.png" alt="Two-section wings" width="420"> |
| **Collapsed.** A black pill, the time, and a live indicator while audio plays. | **Two sections and the island.** The clock sits in the notch by default. |
| <img src="docs/notch-player.png" alt="Player with lyrics" width="420"> | <img src="docs/settings-widgets.png" alt="Widget settings" width="420"> |
| **Player.** Artwork, scrubber, transport, synced lyrics. | **Widgets.** Live preview, and drag-and-drop slots. |

| <img src="docs/notch-timer.png" alt="Timer ruler" width="420"> | |
| **Timer.** Drag the tick ruler to pick a length, then Start Timer. | |

The collapsed pill hangs from the screen edge so it reads as hardware, not as a window.

**Setting a timer.** Click the Timers widget and the notch opens as a ruler: every tick is a minute, drag left or right (the marker follows your cursor), and the big readout shows the length. Start Timer counts down in the pill and the Timers widget. Wings only exist while you need them.

<p align="center">
  <img src="docs/settings-appearance.png" alt="Appearance settings" width="700">
</p>

---

## Where your data lives

```
~/Library/Application Support/Soffit/
├── settings.json          everything in Settings
├── presets.json           saved looks
├── notes.json             Quick Note
├── artwork/               downloaded album art, downscaled
└── lyrics/                cached LRC records, one per track
```

Reveal it with `open "$HOME/Library/Application Support/Soffit"`.

Soffit has no account and no analytics. It makes exactly these network requests:

- `lrclib.net` for lyrics
- `open-meteo.com` and `geocoding-api.open-meteo.com` for weather
- Spotify's artwork CDN, for the cover of the current track

Everything else — calendar, reminders, clipboard, timers, battery, system load, or the contents of your shelf — stays on the Mac.

---

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| No track appears in the player | Open **Settings → Permissions**, start the player, and press **Allow** beside it. If the row says macOS never answered, quit Soffit and reopen it from Finder, not from a terminal, then press Allow again. |
| Calendar says "Allow access" after you allowed it | macOS caches the decision per bundle. Toggle it off and on in **Privacy & Security → Calendars**, then relaunch. |
| Weather stays on "Locating…" | Allow Location, or type a city in **Settings → Behaviour → Weather** to pin it. Geocoding needs a moment on the first fetch. |
| Lyrics say "No lyrics found" | LRCLIB does not have a synced record for that track. Instrumentals and very new releases are the usual causes. Nothing is sent except artist, title, album and duration. |
| Audiobook title is missing | Expected on macOS 15.4 and later: the system now-playing service no longer answers third-party apps, so Books playback cannot be read. The transport buttons still work. |
| Hovering does nothing | Check **Settings → Behaviour → Open on hover**. `⌥⌘N` and clicking the notch always work. |
| The notch vanished during a video | That is **Hide in full screen**. Turn it off in Behaviour. |
| Presets import does nothing | The file must be a JSON array of presets exported by Soffit itself. |
| The installer refuses with a checksum mismatch | Re-run it. If it repeats, download the zip and `SHA256SUMS` from the same release and run `./install.sh path/to/Soffit-2.0.0.zip`. |
| Login item disappears after an update | Toggle **Launch at login** off and on in Settings; replacing the bundle drops the registration. |

Something not on this list? [Open an issue](https://github.com/landonring/Soffit/issues).

---

## Build from source

Requirements: macOS 14 or later and Xcode 16 (Swift 6) for `swift build`, `lipo`, `iconutil` and `sips`. There are no package dependencies — `Package.swift` lists one target.

```bash
git clone https://github.com/landonring/Soffit.git
cd Soffit
./build.sh
```

`build.sh` cross-compiles `arm64` and `x86_64` into separate scratch paths, merges them with `lipo`, generates the `.icns` from `Resources/icon-1024.png`, signs with whatever identity is in your keychain, verifies the result and packages it. It prints exactly three files to publish:

```
dist/Soffit-2.0.0.zip
dist/SHA256SUMS
dist/Soffit.app
```

The built app is about 6.7 MB; the executable is 6.4 MB and universal (`x86_64 arm64`). Building on an Intel Mac produces the same universal binary as on Apple silicon.

### Signing

| Keychain state | Result |
| --- | --- |
| Developer ID Application | Hardened runtime, timestamped, and notarized when `NOTARY_PROFILE` is set |
| Apple Development | Signed, works locally and over a terminal install, no notarization |
| No identity | Ad-hoc signed; the installer warns but still installs |

Notarization needs a paid Apple Developer account, so it is skipped unless you export a `notarytool` keychain profile and set `NOTARY_PROFILE`.

### Installing a build you made

```bash
./install.sh dist/Soffit-2.0.0.zip --prefix "$HOME/Applications" --no-launch
```

The script verifies `dist/SHA256SUMS` and the signature before it copies anything, exactly as it does for a release download.

### Publishing a release

1. Bump `VERSION` in `build.sh`, `SCRIPT_VERSION` in `install.sh`, `CFBundleShortVersionString` in `Info.plist` and the filenames in this README.
2. `./build.sh`, then copy `install.sh` into `dist/` so the published script is the same text you tested.
3. Verify: `cd dist && shasum -a 256 -c SHA256SUMS`, then `ditto -x -k Soffit-2.0.0.zip /tmp/check` and `codesign --verify --deep --strict /tmp/check/Soffit.app`.
4. Create a release tagged `v2.0.0` on GitHub and attach exactly three files: `install.sh`, `Soffit-2.0.0.zip`, `SHA256SUMS`.

`releases/latest/download/...` always resolves to the newest release, so the install command never changes between versions.

### Project layout

```
Sources/Soffit/
├── main.swift              NSApplication entry
├── AppDelegate.swift       wiring, menu bar item, debug snapshots
├── Panel.swift             environment, NSPanel, spring animator, controller
├── NotchRootView.swift     surface composition and island layering
├── NotchContent.swift      collapsed pill, wings, HUD
├── Widgets.swift           the fifteen widgets
├── PlayerView.swift        player, lyrics panel, shelf, drop handling
├── DesignSystem.swift      notch shape, materials, grain, small components
├── SettingsWindow.swift    the settings app
├── Models.swift            settings, widget kinds, accents
├── SettingsStore.swift     JSON persistence and presets
├── Geometry.swift          notch cutout measurement
├── MediaService.swift      Spotify/Music providers, LRCLIB lyrics, artwork
├── SystemServices.swift    battery, CPU/memory, clipboard, timers, HUD, permissions
└── ContextServices.swift   calendar, reminders, weather, shelf
Resources/icon-1024.png     icon source for the README and the build
docs/                       screenshots
build.sh                    universal build, sign, package
install.sh                  install, update, uninstall
```

---

## License

Source-available, no redistribution. Use it, read it, change it and build your own version for yourself — personal or work use, no fee, no account. You may not redistribute it or a modified build, whether as a fork, a package, an app store listing or part of another product. See [LICENSE](LICENSE).

<p align="center">
  The top of your screen, but useful.
</p>
