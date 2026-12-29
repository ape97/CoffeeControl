<p align="center">
  <img src="docs/images/icon.png" alt="Coffee Control icon" width="128">
</p>

<h1 align="center">Coffee Control</h1>

<p align="center">A menu bar app that keeps your Mac awake, even with the lid closed, lets it sleep normally, or forces it to sleep despite other apps.</p>

<p align="center">
  <a href="#requirements"><img src="https://img.shields.io/badge/macOS-26%2B-black?logo=apple" alt="macOS 26+"></a>
  <a href="docs/DEVELOPMENT.md"><img src="https://img.shields.io/badge/Swift-SwiftUI-orange?logo=swift" alt="Swift"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue" alt="License: MIT"></a>
  <a href="#ai-assisted-development"><img src="https://img.shields.io/badge/built%20with-AI%20assistance-8A2BE2" alt="AI-assisted"></a>
</p>

> [!NOTE]
> This app was developed with AI assistance. See [AI-assisted development](#ai-assisted-development).

## In action

### Switching modes

<p align="center">
  <img src="docs/images/modes.gif" alt="Switching between Awake, Normal and Sleep from the menu" width="720">
</p>

Switch between Awake, Normal and Sleep with one click. The menu bar icon and the status line follow the mode immediately.

### Timer

<p align="center">
  <img src="docs/images/timer.gif" alt="Starting a 30-minute timer that then switches the Mac to Sleep" width="720">
</p>

Limit the current mode, for a duration or until a time of day: after that the Mac goes back to Normal or straight to Sleep. The menu bar shows the time left. The timer is off by default; switch it on under Settings → **Timer**. From **Sleep**, the timer can't wake the Mac: while it sleeps (with the lid closed, for example), nothing runs, so Normal only starts once you wake it yourself.

### Your own durations

<p align="center">
  <img src="docs/images/durations.gif" alt="Adding an 8-hour duration in Settings and starting it from the menu" width="720">
</p>

The timer offers 15 minutes to 4 hours out of the box. Type your own in Settings, in minutes or hours (`45m`, `8h`, `1h 30m`), up to six durations of at most 99 hours.

<sub>The animations are rendered by the app itself from invented demo data; nothing on your Mac is recorded.</sub>

## Features

- **Three modes**: **Awake**, **Normal** and **Sleep**, switched with one click in the menu.
- **Awake**: the Mac never sleeps, not even with the lid closed. The status line shows what the system really reports and the app reverts it if something else resets the setting.
- **Display off, Mac on**: switch off **Keep Display On** and in Awake mode the display turns off as set in System Settings while the Mac keeps running, on battery and charger. The display button in the menu footer (you can hide it in Settings) turns it off right away in any mode, until the next key press or mouse movement.
- **Timer** (optional, switch it on in Settings): keep the current mode for a while, then switch to **Normal** or **Sleep**. Pick from up to six durations of your own (default 15 minutes to 4 hours), or set a time of day (**Until**; tomorrow if it has already passed). The minutes left appear next to the menu bar icon; switching the mode by hand or quitting cancels the timer.
- **Sleep (force sleep)**: the Mac sleeps as if nobody had started `caffeinate`, regardless of which app holds a sleep block (video, screen sharing, `caffeinate -s`).
- **Sleep with a monitor** (optional, off by default): in Sleep mode, closing the lid sleeps the Mac even with an external monitor connected, where macOS would keep running.
- **Mode by monitor** (optional, off by default): pick a mode for with and without an external monitor, e.g. Awake at the desk and Normal on the go. A mode picked by hand stays until the monitor changes; a running timer is not interrupted. A monitor that merely goes to standby while the lid is open doesn't count as unplugged.
- **Closed-lid warning** (optional, off by default): a sound when the Mac stays awake with the lid closed on battery and without a monitor; with **Also on Charger** on the charger too. It has its own volume (50 % by default) and always plays through the built-in speakers, even if the Mac is muted.
- **Closed-lid comfort**: optional Low Power Mode while the lid is closed without an external monitor (your previous power modes are restored on opening) and the built-in display is switched off.
- **Also on Battery** option: when off, the app pauses on battery and the Mac sleeps normally.
- **Safe**: quitting restores everything; Normal mode changes nothing on the system.
- **Updates with one click** (optional, off by default): once a day the app looks up the latest release on GitHub and
  shows "Version X available" in the menu. **Install** downloads it, checks it, replaces the app and restarts it.

## Screenshots

<p align="center">
  <img src="docs/images/main-dark.png" alt="Coffee Control menu (dark)" width="400">
  <img src="docs/images/main-light.png" alt="Coffee Control menu (light)" width="400">
</p>

<table>
  <tr>
    <td align="center"><img src="docs/images/normal-dark.png" width="360"><br>Normal: the Mac sleeps as usual</td>
    <td align="center"><img src="docs/images/sleep-dark.png" width="360"><br>Force Sleep: ignores other apps' sleep blocks</td>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/battery-pause-dark.png" width="360"><br>Paused on battery</td>
    <td align="center"><img src="docs/images/timer-dark.png" width="360"><br>Timer: Sleep in 24 minutes</td>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/timer-until-dark.png" width="360"><br>Timer: until a time of day</td>
    <td align="center"><img src="docs/images/monitor-dark.png" width="360"><br>External Monitor: lid close and automatic mode</td>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/awake-dark.png" width="360"><br>Settings: Awake Mode</td>
    <td align="center"><img src="docs/images/lid-dark.png" width="360"><br>Settings: Closed Lid</td>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/settings-dark.png" width="360"><br>Settings</td>
    <td align="center"><img src="docs/images/update-dark.png" width="360"><br>Update notice in the menu</td>
  </tr>
</table>

## Requirements

- macOS 26 or later on Apple silicon

## Installation

1. Download `CoffeeControl-<version>.zip` from the [latest release](../../releases/latest) and unzip it.
2. Move **CoffeeControl.app** to `/Applications`.
3. Open it. The app is free and ad-hoc signed, not notarized by Apple, so macOS blocks the first launch:
   open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.
   Alternatively, in Terminal: `xattr -dr com.apple.quarantine /Applications/CoffeeControl.app`
4. For the closed-lid feature and force sleep, click **Set Up…** once in the menu (see [Permissions and privacy](#permissions-and-privacy)).

The app starts at login by default; switch this off under Settings (gear icon) → **Open at Login**.
To uninstall, remove the sleep rule under Settings → **Closed Lid** → **Sleep Rule** → **Remove…** if you installed it, quit the app from the menu and move it to the Trash.

## Usage

- Click the menu bar item and pick a mode: **Awake**, **Normal** or **Sleep**.
- **Timer**: switch it on under Settings → **Timer**, then pick a duration in the menu, or a time under **Until** and **Start**, and what follows (**Then Normal** or **Sleep**); **Off** cancels it. Add or remove durations under Settings → **Timer**.
- Settings (gear icon), in four groups: **Awake Mode** (**Keep Display On**, **Also on Battery**, **Turn Display Off Button**), **Closed Lid** (**Warn When Closed** with its **Volume**, **Also on Charger**, **Low Power Mode When Closed**, **Sleep Rule**), **External Monitor** (**Sleep When Lid Closes**, **Switch Mode Automatically**) and **Timer** with its durations. Below them **Check for Updates** and **Open at Login**.
- **Updates**: with **Check for Updates** on, a new version appears in the menu. **Install** downloads it,
  replaces the app and restarts it; **Release Notes** shows what changed, **Skip** hides this version. Your settings and the sleep rule stay.
- Quit with the power button in the menu footer; everything the app changed is restored.

Note: while Awake, a closed MacBook in a bag gets warm and drains its battery. The protections of macOS for low battery and overheating still apply.

## Build from source

```sh
brew install xcodegen
git clone https://github.com/ape97/CoffeeControl.git && cd CoffeeControl
./scripts/check.sh    # build + snapshots + self-test -> RESULT: GREEN
./scripts/deploy.sh   # check, install to /Applications, restart
```

No Apple developer account is needed. Project layout, scripts, signing, screenshots and releases are described in
[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

## Permissions and privacy

Coffee Control asks for no privacy permissions (no Accessibility, no Full Disk Access, no location). It does need
administrator rights for one optional step:

- **Sleep rule (optional, one-time, administrator password).** Closing the lid without sleeping, and forcing sleep, require
  changing system power settings with `pmset`, which only root may do. Clicking **Set Up…** (or Settings → **Closed Lid** → **Sleep Rule** →
  **Install…**) shows the standard macOS password dialog and installs `/etc/sudoers.d/coffeecontrol`. This file allows your
  user to run exactly these commands without a password, and nothing else:
  `pmset -a disablesleep 0|1` and `pmset -c|-b powermode 0|1|2`. The syntax is checked with `visudo` before the file is
  installed. **Remove…** deletes it again. Without the rule, Awake still works with the lid open, but not with it closed,
  and force sleep cannot reset a foreign `disablesleep` setting.
- **No background service.** The app is not a daemon and installs no helper tool. The rule only takes effect when the app runs `sudo -n pmset …`.
- **Other processes.** For the charger case, Sleep mode ends `caffeinate` processes that block system sleep (only `caffeinate` itself, never the program that started it). The app runs `pmset sleepnow` and `pmset displaysleepnow`, which need no special rights.

Everything stays on your Mac, no telemetry. The only network access is the optional update check (off by default): once a
day one request to `api.github.com` for the latest release number of this repository. **Install** downloads that release from GitHub. Nothing about you or your Mac is sent.
The only stored data are your settings in the app's user defaults.

## AI-assisted development

Coffee Control was built with the help of an AI coding assistant: code, comments, documentation and the screenshot
pipeline were written in collaboration with AI. Every change is built and checked with `scripts/check.sh`
(warning-free build, snapshots, self-test, performance test) and the app is in daily use on the maintainer's Mac.
Issues and pull requests are welcome.

## License

MIT, see [LICENSE](LICENSE).
