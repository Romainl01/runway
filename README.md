<div align="center">

<img src="docs/images/icon.png" width="96" height="96" alt="Runway app icon">

# Runway

**Your Claude plan usage, always in the menu bar.**

How much of your 5-hour session and weekly limit is left, at a glance,<br>
a heads-up before you hit the wall, and what is eating your Mac's memory.

[![macOS 26+](https://img.shields.io/badge/macOS-26%2B-000?logo=apple&logoColor=white)](#requirements)
[![Latest release](https://img.shields.io/github/v/release/Romainl01/runway?color=000)](https://github.com/Romainl01/runway/releases/latest)
[![MIT license](https://img.shields.io/badge/license-MIT-000)](LICENSE)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/hero-dark.png">
  <img src="docs/images/hero-light.png" width="760" alt="Runway's menu bar popover: session at 18%, weekly limit at 73%, a per-model weekly limit, usage credits, reset times and a pace projection">
</picture>

</div>

## Install

**[Download Runway.dmg](https://github.com/Romainl01/runway/releases/latest/download/Runway.dmg)**, open it and drag Runway to Applications. The app is signed and notarized by Apple, and updates itself.

Or from the terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/Romainl01/runway/main/install.sh | bash
```

The script downloads the latest release, checks that Apple notarized it, installs it in `/Applications` (or `~/Applications`) and starts it.

### Requirements

- macOS 26 or later, Apple silicon or Intel.
- [Claude Code](https://docs.claude.com/en/docs/claude-code) installed and logged in with a Claude subscription (Pro, Max, Team or Enterprise).

There is nothing to set up: if Claude Code works on your Mac, so does Runway.

## Plan

- **Live usage in the menu bar**: a mini gauge and a number. Pick the session, the weekly limit, both, or just the icon.
- **Every limit in one place**: 5-hour session, weekly limit, per-model weekly limits and usage credits, with reset times and countdowns.
- **Pace projection**: "At this pace: ~34% at reset", or a warning when you are on track to run out before the reset.
- **Notifications** at 50, 80 and 95% of the session and the weekly limit (configurable), once per window, and an optional notice when the session refills.
- **Calm by default**: monochrome until something needs your attention, amber from 80%, red from 95%.
- Personal, Team and Enterprise accounts. Switching accounts in Claude Code is picked up on the next refresh.

## Memory

<img align="right" width="300" src="docs/images/memory-light.png#gh-light-mode-only" alt="Runway's Memory tab: RAM and swap gauges, then simulators, local servers, Claude Code conversations and apps, sorted by memory">
<img align="right" width="300" src="docs/images/memory-dark.png#gh-dark-mode-only" alt="Runway's Memory tab: RAM and swap gauges, then simulators, local servers, Claude Code conversations and apps, sorted by memory">

The second tab shows what is using your RAM, grouped the way you think about it:

- **Simulators**, with the app open in each.
- **Local servers** (`next dev`, `expo start`, `vite`…), by project and port.
- **Claude Code conversations**, by title.
- **Apps**, with their helper processes counted in.

The menu bar adds the memory in use, coloured by macOS memory pressure rather than by a raw percentage: full RAM is fine as long as the system is not compressing or swapping.

An amber dot marks what is probably safe to stop: a simulator idle for 30 minutes or with no app open, a dev server whose terminal is gone, a duplicate server, or a conversation with no message for 2 hours.

Hover a row and click **Stop**, then confirm. Runway quits apps the normal way, so they can ask to save, and asks again before forcing one; it stops servers and conversations with `SIGTERM` and shuts simulators down with `simctl`. It re-checks the process before signalling, so it never hits a process that reused the same id, and it never touches system processes or other users' processes.

<br clear="right">

## Privacy

Claude Code keeps its OAuth token in your login keychain. Runway reads it with `/usr/bin/security` (the tool Claude Code itself uses, so macOS does not prompt), then asks Anthropic's usage endpoint for your limits.

- **The token goes to `api.anthropic.com` and nowhere else.** It is never stored, logged or displayed, and Runway never refreshes it: if it expires, opening Claude Code fixes it.
- **No account, no analytics, no server of ours.** The only other network call is the update check against this repository's releases.
- **Gentle on the API.** Runway refreshes every 4 to 5 minutes, when you open it and when your Mac wakes up. Every request goes through a single gate: at least 60 s apart, at most 20 an hour, and a `Retry-After` from the server is honoured in full. The last values are cached, so a relaunch shows them without calling again.
- The Memory tab reads the process table locally. Nothing about your processes leaves your Mac.

## Troubleshooting

| You see | What to do |
|---|---|
| **Claude Code not detected** | Install Claude Code and run `claude` once to log in. |
| **Claude Code connection expired** | Open Claude Code. Runway picks up the new token by itself. |
| **Not signed in to Claude.ai** | Claude Code is set up with an API key, not a Claude.ai account. Run `claude`, type `/login` and pick your Claude.ai (Pro or Max) account. |
| **Keychain locked** | Log out of your Mac and back in: macOS unlocks the keychain at login, and offers to update it if your Mac password changed. |
| **Keychain inaccessible (128)** | macOS refused Runway access to Claude Code's login. Run `claude` and `/login` to save it again. For another number, [open an issue](https://github.com/Romainl01/runway/issues) with it. |
| **Call limit reached · back at 16:21** | Anthropic is rate-limiting usage reads for your account. Runway waits until that time; retrying earlier would only extend the limit. |
| **The numbers look stale** | Click ↻ in the popover. If the last call was under a minute ago, the refresh is queued, not dropped. |

## Uninstall

Quit Runway (⏻ in the popover), then:

```sh
rm -rf /Applications/Runway.app ~/Applications/Runway.app
defaults delete com.romainlagrange.runway
```

## Build from source

Requires Xcode 26.

```sh
git clone https://github.com/Romainl01/runway.git && cd runway
swift test                  # core logic tests
./scripts/build-app.sh      # builds build/Runway.app, ad-hoc signed
open build/Runway.app
```

`Sources/RunwayCore` holds everything testable and has no UI: the API client, keychain access, call gate, polling, pace projection, notifications and the memory scanner. `Sources/Runway` is the SwiftUI menu bar app; `Theme.swift` holds every design token. The copy lives in `Resources/Localizable.xcstrings` (English and French).

<details>
<summary><b>QA mode: fixtures and scenarios, without touching the network</b></summary>

```sh
APP=build/Runway.app/Contents/MacOS/Runway
RUNWAY_FIXTURE=Tests/Fixtures/usage-sample.json RUNWAY_NOW=2026-11-26T13:47:00Z $APP --preview-window
```

| | |
|---|---|
| `--preview-window` | Shows the popover in a regular window. |
| `RUNWAY_FIXTURE=<json>` | Serves a JSON file instead of the keychain and the API. |
| `RUNWAY_NOW=<ISO 8601>` | Shifts the clock so the fixture's reset times stay in the future. |
| `RUNWAY_THEME=system\|light\|dark\|glass` | Theme for this run, over the one picked in Settings (not saved). |
| `RUNWAY_CHEATCODES=1` | Right-click menu on the popover header (on by default with a fixture or the preview window). |
| `RUNWAY_SCENARIO=<id>` | Plan states: `calm`, `warning`, `critical`, `creditsCap`, `overflow`, `personal`, `loading`, `offline`, `expired`, `claudeCodeMissing`, `notSignedIn`, `keychainLocked`. |
| `RUNWAY_SCENARIO=mem-<id>` | Memory states: `medium`, `calm`, `critical`, `hover`, `confirm`, `stopping`, `stopped`, `busy`, `loading`, `overflow`. |
| `RUNWAY_TAB=plan\|memory` | Opens on that tab. |
| `RUNWAY_SCREEN=settings` | Opens on the settings screen. |
| `RUNWAY_LIVE_MEMORY=1` | With a fixture: this Mac's real processes, with a Stop that never signals anything. |
| `RUNWAY_SNAPSHOT=<png>` | With `--preview-window`: writes the window as a PNG, then quits. |
| `RUNWAY_DUMP_MENUBAR=<dir>` | Exports sample menu bar labels as PNG. |
| `RUNWAY_DEBUG=1` | Logs HTTP statuses to stderr, never the token. |

Append `-AppleLanguages '(fr)'` for the French UI. In QA runs, right-clicking the popover header offers the same scenarios at runtime; a scenario is drawn over the live data and the refresh button leaves it. The theme (System, Light, Dark, Glass) is in Settings.

</details>

## Disclaimer

Runway is an independent project, not affiliated with or endorsed by Anthropic. It relies on the usage endpoint behind Claude's own usage page, which is undocumented and may change without notice. "Claude" and "Claude Code" are trademarks of Anthropic.

## License

[MIT](LICENSE) © Romain Lagrange
