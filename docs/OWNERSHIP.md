# Owning the code: path from GPL-derived to fully NitNotch

NitNotch began as a modified copy of Boring Notch, which is licensed GPL-3.0. While any of
that code remains, NitNotch must stay GPL-3.0 (see `NOTICE`): it may be sold, but every buyer
gets the source under the same licence. To sell NitNotch under a licence of its own choosing,
the inherited code must be replaced, or every author of the remaining code must agree to a
relicence. **Talk to a lawyer before changing `LICENSE`.** This file tracks where inherited code
remains so it can be replaced on purpose, area by area.

## Progress

- **2026-12-13, music layer replaced** (step 2 below). `MediaControllers/` (all five controllers),
  `MusicManager`, `PlaybackState`, `AppleScriptHelper` and `MediaChecker` are gone; the new
  layer is `nit/Playback/` plus a rewritten `managers/MusicManager.swift`. YouTube Music (desktop
  client) was dropped. By the line-match measure below: **53 % → 46 %** of meaningful lines still
  match upstream verbatim (it over-counts slightly: generic lines match even when written fresh).

- **2026-12-13, more rewrites:** dead code removed (≈850 lines); rewritten: volume,
  brightness and keyboard light, battery, camera, calendar data, the player's button layout,
  media keys, NotchCoordinator, and sharing and dropping (`nit/Share/`). Now **30 %** by the
  line-match measure.
- **What's left, largest first:** `NitNotchApp` and `ContentView` (the window and notch
  scaffold), `ShelfItem` and temp-file storage, `CalendarView`'s list, `XPCHelperClient` and
  the helper, `NotchHomeView`, `NotchViewModel`, `PanGesture`, `Constants`.

- **2026-12-13, end of day:** the app scaffold (`NitNotchApp`, now `nit/App/NotchDisplays` and
  `NotchDragWatch`), `ContentView`, `NotchViewModel`, `NotchCoordinator`, the Tray model, saving
  and bookmarks, the helper and its client, sizing, the notch window and Space (the MPL-licensed
  `CGSSpace` from Parrot is replaced too), media keys, drag detection, the settings window and
  more are rewritten or removed.
- **A fairer measure.** The plain line match below over-counts: ordinary lines like
  `.transition(.opacity)` match in any SwiftUI app. Counting only *distinctive* upstream lines
  (longer than 40 characters and occurring once in upstream) gives **36 % this morning → 7.7 %**
  (374 of 4,848 long lines).
- **What remains is mostly functional, not creative:**
  - settings key declarations in `models/Constants.swift` (64 lines). Their names must stay
    exactly as they are so users' saved settings keep working;
  - single settings toggles (`Defaults.Toggle("Show on all displays", key: .showOnAllDisplays)`);
  - a few lines in each of about 15 rewritten files, for example `case .text(let string):`.
- **Before changing `LICENSE`:** have a lawyer review this list and the git history. They
  decide whether the remaining lines are a copyright concern, or whether, for example, the
  settings keys should be renamed with a migration. Until then the app stays GPL-3.0.

- **2026-12-13, later:** the share target, onboarding, header, notch shape, settings keys
  (same stored names) and the last small files rewritten; **no source file carries an upstream
  author header**. Distinctive measure: **5.1 %**, all generic declarations and one-line
  toggles. The switch itself is prepared in `LICENSE-SWITCH.md`, waiting for legal review.

## Where it stood before the rewrites (measured 2026-12-13)

`git blame` on the `independence` branch, which keeps the full history: a line counts as
inherited if it was last changed in a commit from before the fork (on or before 2026-10-31).

- About **23,400 lines** of app source today; **≈13,900 inherited** (≈ 55–60 %), in **102 files**.
- Entirely NitNotch's own so far: the music player and lyrics (`nit/Music`), the Tray
  (`nit/Tray`), agents and developer features (`nit/Agents`), licensing (`nit/Licence`), metrics,
  feedback, updates, glyphs, theme and motion, settings pages, onboarding pages, the website.

| Area | Inherited lines | Biggest files |
|---|---:|---|
| `components/Shelf` (Tray internals) | 3,377 | `ShelfItemViewModel` 1,111 · `ImageProcessingService` 319 · `ShelfItemView` 296 · `TemporaryFileStorageService` 240 · `ShelfItem` 227 |
| `managers` | 1,993 | `MusicManager` 591 · `VolumeManager` 374 · `BatteryActivityManager` 322 · `WebcamManager` 310 · `CalendarManager` 203 |
| `MediaControllers` | 1,805 | `YouTubeMusicController` 482 · `NowPlayingController` 407 · `YouTubeMusicNetworking` 243 · `SpotifyController` 200 · `AppleMusicController` 198 |
| `extensions` | 1,042 | `NSItemProvider+LoadHelpers` 198 and many small helpers |
| `models` | 941 | `NotchViewModel` 203 · `BatteryStatusViewModel` · `EventModel` |
| App and window | ≈1,600 | `NitNotchApp` 524 · `ContentView` 441 · `NotchCoordinator` 293 · `sizing/` · `NotchWindow` |
| `components/Settings`, `Calendar`, `Notch`, `Onboarding`, `Webcam` | ≈1,550 | `MusicSlotConfigurationView` 356 · `CalendarView` 398 |
| System glue | ≈1,350 | `MediaKeyInterceptor` 266 · `XPCHelperClient` 244 · `NitNotchHelper` 188 · `CalendarServiceProviding` 283 · `observers/`, `helpers/` |

Re-measure after each replacement; the commands are at the end.

## Order of replacement

Replace whole units behind a clear interface, written fresh from what the unit must *do*
(its behaviour and tests), not by editing the old file line by line. Each step ships on its
own and keeps the tests passing.

1. **Tray internals** (3.4k): a new item model, a store and actions. Most of the behaviour is
   already redefined by the Tray (`nit/Tray`); the old view model mainly feeds the right-click
   menu, drag-out and Quick Look.
2. ~~**Music sources**~~ **Done 2026-12-13**: `nit/Playback/` (`MusicSource`, `SystemNowPlayingSource`,
   `ScriptedPlayerSource`, `Lyrics`) and a new `MusicManager`; YouTube Music dropped.
3. **System managers** (volume, brightness via the helper, battery, webcam, calendar):
   small, well-specified, with straightforward Apple APIs.
4. **The window and the notch scaffold** (`NitNotchApp`, `ContentView`, `NotchCoordinator`,
   `NotchViewModel`, `sizing`): the riskiest, so do it last and in small steps, guided by
   `docs/NOTCH_DESIGN.md`.
5. **Extensions and helpers:** remove the unused ones, rewrite the rest as needed.

Third-party packages (MIT/BSD/MPL, see `THIRD_PARTY_LICENSES`) are not affected; their licences
allow use in software under any licence, as long as their notices ship.

## Measuring

```sh
UP=b7611bbf32c627a3427408fc142486900d71a23f   # last upstream commit
git ls-tree -r --name-only independence -- NitNotch NitNotchHelper | grep -E '\.(swift|metal|m|h)$' |
while read f; do
  git blame --line-porcelain independence -- "$f" | grep -E '^[0-9a-f]{40} ' | cut -d' ' -f1 |
  while read sha; do git merge-base --is-ancestor $sha $UP && echo up || echo own; done | sort | uniq -c
done
```

After the `independence` history is retired, keep a copy of it, since the measurement needs it.

Distinctive-line measure (closer to "copied expression"): only lines over 40 characters that
occur exactly once in upstream count; see the end of this section for the script it extends.

On the fresh-history branch (`app-main`), blame can't see upstream. This line-match estimate works
anywhere the upstream commit's objects exist: it counts current non-trivial lines that appear
verbatim in upstream.

```sh
UP=b7611bbf32c627a3427408fc142486900d71a23f
mkdir -p /tmp/up && git archive $UP | tar -x -C /tmp/up
python3 - /tmp/up <<'EOF'
import os, sys
def lines(root):
    for d, _, fs in os.walk(root):
        if 'Tests' in d: continue
        for f in fs:
            if f.endswith(('.swift', '.m', '.h', '.metal')):
                yield [l.strip() for l in open(os.path.join(d, f), errors='ignore')]
ok = lambda l: len(l) > 12 and not l.startswith(('//', 'import ', '}', '{'))
up = {l for ls in lines(sys.argv[1]) for l in ls if ok(l)}
mine = [l for root in ('NitNotch', 'NitNotchHelper') for ls in lines(root) for l in ls if ok(l)]
print(f"{sum(l in up for l in mine)}/{len(mine)} lines match upstream")
EOF
```
