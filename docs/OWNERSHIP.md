# Owning the code: path from GPL-derived to fully NitNotch

NitNotch began as a modified copy of Boring Notch, which is licensed GPL-3.0. While any of
that code remains, NitNotch must stay GPL-3.0 (see `NOTICE`): it may be sold, but every buyer
gets the source under the same licence. To sell NitNotch under a licence of its own choosing,
the inherited code must be replaced, or every author of the remaining code must agree to a
relicence. **Talk to a lawyer before changing `LICENSE`.** This file tracks where inherited code
remains so it can be replaced on purpose, area by area.

## Where it stands (measured 2026-12-13)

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
2. **Music sources** (1.8k + `MusicManager` 0.6k): one `MusicSource` protocol, with Now Playing,
   Spotify and Apple Music implementations; drop YouTube Music if it isn't worth keeping.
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
