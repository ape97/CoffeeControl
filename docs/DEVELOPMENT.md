# Development

Everything you need to change, build, install and release Coffee Control yourself.

## Prerequisites

- macOS 26 or later, Xcode 26 or later
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`

The Xcode project is generated from `project.yml` and not checked in. Run `xcodegen generate` and open
`CoffeeControl.xcodeproj` if you want to work in Xcode; the scripts below generate it themselves.

## Project layout

```
project.yml                 XcodeGen project (version in MARKETING_VERSION)
Config/Signing.xcconfig     ad-hoc signing by default, optional Config/Local.xcconfig
CoffeeControl/
  App/                      app entry, AppModel (state, settings), KeepAwake (modes, assertions, lid), SleepHelper (sudo rule, pmset), WarningSound, UpdateCheck, UpdateInstaller, SelfTest, StructureTest
  UI/                       MenuView, SettingsPage, DesignKit (shared styles)
  Resources/                Info.plist, asset catalog (app icon)
scripts/                    check, deploy, status, screenshots, release, idle, measure-menu, icon
docs/                       PLATFORM.md (tested macOS/Xcode), images/ (README screenshots)
```

## Scripts

| Script | What it does |
|---|---|
| `./scripts/check.sh` | The gate. Warning-free Release build, invisible snapshots of every page into `build/check/`, self-test, performance test. Ends with `RESULT: GREEN` or `RED`. Changes nothing on the system. |
| `./scripts/deploy.sh` | Runs the check; only if green, installs to `/Applications`, restarts the app and measures idle CPU. |
| `./scripts/status.sh` | Shows the installed version, running state, login item and signature, and compares the system with the last tested one in `docs/PLATFORM.md`. |
| `./scripts/screenshots.sh` | Renders every page with demo data and composes the README images in `docs/images/`: every page in dark mode, the main page in light mode too. Each animation in `scripts/scenes/*.json` (cursor, clicks and captions over the rendered pages, `compose.swift --scene`) becomes `docs/images/<name>.gif`; the app icon is copied to `docs/images/icon.png`. GIFs need `ffmpeg` (`brew install ffmpeg`). |
| `./scripts/release.sh` | Builds the downloadable, ad-hoc signed and stripped `build/release/CoffeeControl-<version>.zip`. |
| `./scripts/idle.sh [seconds]` | Measures the running app's CPU use and memory footprint with the menu closed. |
| `./scripts/measure-menu.sh` | Measures CPU use while the menu is open (start it, then use the menu). |
| `./scripts/icon.sh <sf-symbol> <top-hex> <bottom-hex>` | Generates the app icon in all sizes into the asset catalog (uses `scripts/icon.swift`). |

Typical loop: edit, `./scripts/check.sh`, look at `build/check/*.png`, then `./scripts/deploy.sh` to use it.

## Command-line modes

The app binary (`CoffeeControl.app/Contents/MacOS/CoffeeControl`) understands a few arguments used by the scripts:

- `--snapshot <base>` renders the menu off-screen to `<base>-light.png`, `<base>-dark.png` and `<base>-symbol.png`
  and exits. No window is shown. Combine it with state flags: `--settings` (settings page), `--sleep` (Sleep mode),
  `--off` (Normal mode), `--blocked` (foreign sleep blocks present), `--nohelper` (no sleep rule), `--closed` (lid closed),
  `--battery` (paused on battery), `--error` (setup error shown), `--timer <minutes> --left <minutes>` (running timer,
  `--then-sleep` for Then Sleep), `--times a,b,c` (own durations in minutes), `--no-timer` (timer switched off),
  `--max-height <points>` (settings list scrolls, as on a small display), `--until` (timer running until 18:00),
  `--group <awake|lid|monitor|timer>` (a group's own page, with `--settings`), `--warn` (closed-lid warning on), `--no-display-button` (footer without the display button), `--auto-mode` (mode by monitor switched on), `--display-off`
  (Keep Display On switched off), `--draft <text>` (text typed into the duration field), `--update <version>` (pretends a newer release exists), with `--installing` or `--install-failed` in that state.
- `--demo` (with `--snapshot`) uses invented data, so screenshots never show your own system.
- `--selftest <file.json>` runs the logic tests of the mode machine and writes the result as JSON.
- `--structuretest <file.json>` checks that menu updates stay structurally quiet (otherwise macOS keeps resetting the pointer) and writes the result as JSON.
- `--check-update <file.json>` asks GitHub once for the latest release, exactly like the update check, and writes the
  result as JSON (current and latest version, whether the notice would show and could be installed). Manual test only, never part of `check.sh`.

## Signing

Builds are ad-hoc signed (`Config/Signing.xcconfig`), so no developer account is needed. macOS ties the login item to
the code signature, so with ad-hoc signing you may have to switch **Open at Login** on again after a rebuild. To sign
with your own certificate, create the git-ignored `Config/Local.xcconfig`:

```
CODE_SIGN_IDENTITY = Apple Development
DEVELOPMENT_TEAM = YOURTEAMID
```

## Releasing

Every published release reaches users who switched on **Check for Updates** within a day, so releases are deliberate:

- Only GitHub releases count: commits, pushes and tags never trigger the notice, and neither do drafts or pre-releases
  (`releases/latest` skips them). Use `gh release create … --prerelease` for a build someone should try first.
- Bundle small changes; documentation, images and scripts alone don't need a release.
- Tag every release `v<version>` with a plain numeric version (`1.10.0` is newer than `1.9.3`).
- Never publish a release just to test updates: install a build with a lower version and start it with `--install-update`.
  It starts normally and then does what a click on **Install** does with the latest published release.

1. Raise `MARKETING_VERSION` in `project.yml`.
2. `./scripts/check.sh` must be green; refresh the README images with `./scripts/screenshots.sh` if the UI changed.
3. `./scripts/release.sh` builds the zip. It always signs ad hoc, even with `Local.xcconfig` present, because a personal
   certificate would put the developer's name into the signature, and it strips the binary so no build paths remain.
   The signature's designated requirement is the bundle identifier instead of the ad-hoc default (one exact build), so
   permissions granted in System Settings stay valid after an update.
4. Commit, tag and publish, for example with the GitHub CLI:
   ```sh
   git tag -a v1.3.0 -m "Coffee Control 1.3.0" && git push origin v1.3.0
   gh release create v1.3.0 build/release/CoffeeControl-1.3.0.zip --title "Coffee Control 1.3.0" --notes "…"
   ```

## After a macOS or Xcode update

Run `./scripts/status.sh`. If the system differs from the last `tested:` line in `docs/PLATFORM.md`, run
`./scripts/check.sh`, fix what broke and append a new `tested:` line. `docs/PLATFORM.md` also lists the system
interfaces most likely to change (`pmset` names and values, IORegistry keys).

## How it works

- Power assertions via `IOPMAssertion` (like `caffeinate -dims`); kernel state is read from `IOPMrootDomain`, idle time from `IOHIDSystem`.
- **Awake** has two layers: the assertions, and `pmset -a disablesleep 1`, which is required for a closed lid. The status
  line shows what the kernel reports (`SleepDisabled`), not what the app assumes. Every 2 s (Awake only, registry reads only)
  it checks whether someone reset `disablesleep` and reverts that.
- **Normal**: no tick, no assertions, nothing changed on the system.
- **Sleep**: foreign assertions are ignored and a foreign `disablesleep 1` is reset to 0. With the lid closed (no external
  monitor) the Mac sleeps immediately (`pmset sleepnow`). With an external monitor macOS keeps running, unless
  **Sleep When Lid Closes** (Settings → **External Monitor**) is on: then closing the lid sleeps the Mac once per closing, so it can be woken and
  used with the lid closed. With the lid open the app reproduces the sleep timeouts from System
  Settings: idle time against `displaysleep`/`sleep` of the current power source, display off first, sleep at the earliest
  one minute later, and only while foreign assertions exist. On the charger even `sleepnow` does not override
  `PreventSystemSleep` (`caffeinate -s`), so the app ends the `caffeinate` processes holding it before sleeping.
- **Lid and power source** changes arrive as notifications (`kIOPMMessageClamshellStateChange`, `kIOPSNotifyPowerSource`), no polling. On closing without an external monitor, power modes per source are saved (written back exactly on opening) and the built-in display is turned off.
- **Display off by hand**: Awake releases its display assertion, then `pmset displaysleepnow`; input since then (`HIDIdleTime`)
  brings the assertion back on the next tick.
- **Mode by monitor**: `didChangeScreenParametersNotification` and waking start a 5 s wait (monitors vanish briefly on waking and
  lid close), then the mode switches only if the monitor state differs from the last one handled. No polling. While the displays are off with the lid open, a
  missing monitor is not judged (many drop the connection in standby); waking the displays or closing the lid checks again.
- **Closed-lid warning**: the sound plays right on closing or unplugging, and only if the sleep rule really keeps the Mac awake. On the charger (option) only closing the lid counts, so a docked monitor going to standby stays silent.
  `WarningSound` sets volume and mute of the built-in speakers for the length of the sound and puts them back, unless someone changed them meanwhile.
  If a monitor was connected just before, it waits 5 s, since monitors vanish briefly on lid close.
- **Sleep rule**: `/etc/sudoers.d/coffeecontrol` (root:wheel 0440) is written to a temp file, validated with `visudo -cf`
  and only then moved into place, so a broken rule can never lock out `sudo`. `pmset` is called as `sudo -n`, and only
  calls from the fixed list in `App/SleepHelper.swift` are executed.
- Quitting restores everything; after a crash the next launch re-aligns. Only what the app set itself is reverted.
- The UI is SwiftUI in a `MenuBarExtra` (window style); the login item uses `SMAppService`.
- **Update check** (`App/UpdateCheck.swift`, off by default): at most once a day (on launch, when the menu opens, after
  waking; no timer) a single `GET https://api.github.com/repos/ape97/CoffeeControl/releases/latest`. A newer version
  shows a notice in the menu. Nothing is downloaded or installed until the user presses **Install**.
- **Update installer** (`App/UpdateInstaller.swift`): downloads `<App>-<version>.zip` of that release, compares its SHA-256
  with the `digest` GitHub reports, checks bundle id, version, macOS requirement and code signature, swaps the bundles
  (the old app goes back if that fails) and restarts the app. The builds are ad-hoc signed, so the origin is vouched for
  by HTTPS and this GitHub repository, not by a developer certificate. The zip name and the tag `v<version>` must stay as
  `scripts/release.sh` makes them, otherwise **Install** finds no download.

## Contributing

Merged pull requests keep their commits and author (merge commit or squash on GitHub, never copied over by hand), so
everyone who contributed appears under Contributors. The release notes thank them by name.

Keep changes small and focused, run `./scripts/check.sh` before opening a pull request, and describe what you tested.
Settings get a short explanation below them (`SettingNote` in `UI/DesignKit.swift`).
