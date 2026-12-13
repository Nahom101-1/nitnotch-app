# Contributing

Thanks for helping with NitNotch.

## Before you start

- Search the issues first, and open one to discuss anything large before writing it.
- Work on a branch from `main` and keep each pull request to one change.

## Building and testing

```bash
open NitNotch.xcodeproj
xcodebuild test -project NitNotch.xcodeproj -scheme NitNotch -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
```

New Swift files go under `NitNotch/nit/`, a folder Xcode picks up automatically. Other folders
are listed file by file in the project.

## Style

- Colours come from the cover palette (`MusicManager.ink`) and `NitTheme`; spacing, radii and
  type sizes from `NitTheme.Space`, `.Radius` and `.Size`.
- Every animation uses one of the springs in `NitMotion`, and continuous motion stops under
  Reduce Motion (`NitMotion.allowsAmbientMotion`).
- Comments explain why, not what.
- Add tests in `NitNotchTests/` for logic that can be tested without the UI.

## Pull requests

Describe the change, include a screenshot or recording for anything visible, and link the issue
it closes. By contributing you agree that Nahom Berhane Admasu may use, change and distribute your work as part of NitNotch under any licence.

## Reporting bugs

Use the bug report form and include your macOS version, the NitNotch version (Settings → About)
and steps to reproduce.
