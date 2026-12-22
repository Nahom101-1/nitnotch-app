<p align="center"><img src="NitNotch/Assets.xcassets/AppMark.imageset/mark@2x.png" width="128" alt="NitNotch icon"></p>
<h1 align="center">NitNotch</h1>
<p align="center"><em>A record player that lives in your notch.</em></p>

NitNotch turns the MacBook notch into a small listening room. When music plays, the notch takes
on the cover's colours, a record spins beside the camera, and the lyrics can follow along. When
nothing plays, it stays a quiet black notch.

## What it does

- **Now Playing**: the cover as a record sleeve, a waveform scrubber, glass controls and an
  optional lyrics view. Works with Apple Music, Spotify or any app
  through Now Playing.
- **Closed-notch glyphs**: a spinning record, track changes, synced lyrics beside or under the
  notch, charging, Bluetooth audio, AirDrop, a focus timer and terminal pings. One at a time.
- **Gestures**: two-finger swipe to skip, ⌥-scroll for volume, long-press to love a song.
- **Spotify**: connect your own Spotify app to save songs to Liked Songs from the notch.
- **Share cards**: drag the cover out to share a card for the song.
- **Calendar and reminders**, **a file shelf** with AirDrop and Quick Share, **volume and brightness
  HUDs**, **battery**, and **a mirror**.

Everything moves on one set of springs and respects Reduce Motion.

## Install

```bash
brew install --cask nahom101-1/tap/nitnotch
```

Or download the DMG from [nitnotch.nahom.no](https://nitnotch.nahom.no). NitNotch is free and
updates itself. Builds aren't notarised yet, so on first launch allow it in System Settings →
Privacy & Security.

## Requirements

- macOS 14 Sonoma or later (Liquid Glass on macOS 26)
- A Mac with a notch for the full effect; other displays get a virtual notch

## Building

```bash
git clone https://github.com/Nahom101-1/nitnotch-app.git
cd nitnotch-app
open NitNotch.xcodeproj   # Xcode 26 or later, then ⌘R
```

From the command line:

```bash
xcodebuild -project NitNotch.xcodeproj -scheme NitNotch CODE_SIGNING_ALLOWED=NO build
xcodebuild test -project NitNotch.xcodeproj -scheme NitNotch -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
```

To try a build, `scripts/install-dev` installs it to `~/Applications` and launches it. It signs with
the app's entitlements; a copy without them idles at ~10 % CPU, so measure only builds installed this way.

### Releasing

`scripts/version bump patch && scripts/version tag "notes" && git push app HEAD:main --follow-tags`
publishes a release through GitHub Actions. One-time setup: [docs/RELEASING.md](docs/RELEASING.md).

### Usage data

Anonymous usage data (TelemetryDeck) is off unless the user turns it on in onboarding or
Settings → About, and only builds made with an app ID can send it. Release builds pass it in:

```bash
xcodebuild -project NitNotch.xcodeproj -scheme NitNotch -configuration Release \
  NITNOTCH_TELEMETRY_APP_ID=<your TelemetryDeck app ID> build
```

Without it (every development build and every fork), nothing is sent and the switch is hidden.

The app icon is drawn by `scripts/render_icon.swift`. `scripts/nitnotch` is a small CLI that
flashes a ping in the notch when a terminal command finishes.

## Licence

© 2026 Nahom Berhane Admasu. NitNotch is free software under the
[GNU General Public License v3](LICENSE) or later. It began as a modified copy of
[Boring Notch](https://github.com/TheBoredTeam/boring.notch) (GPL-3.0). Third-party components
and their licences are listed in [THIRD_PARTY_LICENSES](THIRD_PARTY_LICENSES).
