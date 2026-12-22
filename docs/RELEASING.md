# Releasing NitNotch

A release is one command and one push. GitHub Actions does the rest: builds the app, signs it,
notarises it (with a Developer ID), makes the DMG, signs the update, creates the
GitHub release; `scripts/deploy-site` then publishes the website.

## Every release

```sh
scripts/version bump patch            # or minor / major; prints the new version
scripts/version tag "What's new, in a sentence or two."
git push app HEAD:main --follow-tags  # pushing the tag starts the Release workflow
```

Watch it in GitHub → Actions → Release. When it's green:
- `https://<site>/downloads/NitNotch.dmg` is the new build.
- Installed copies see the update through Sparkle.
- `site/appcast.xml` is committed back to `main`.

To build locally instead (no publishing): `scripts/release.sh 1.2.3`, which reads `release.env`.

### Homebrew

The cask lives in [Nahom101-1/homebrew-tap](https://github.com/Nahom101-1/homebrew-tap)
(`Casks/nitnotch.rb`); users install with `brew install --cask nahom101-1/tap/nitnotch`. Once the
DMG is published, point the cask at it:

```sh
scripts/update-cask 1.2.3
```

Installed copies update themselves through Sparkle (`auto_updates true`), so the cask only
matters for new installs. The official homebrew/cask needs a notarised app (section 4).

## One-time setup

Set these once. Values marked *variable* go in GitHub → Settings → Secrets and variables → Actions
→ **Variables**; *secret* goes under **Secrets**. With the GitHub CLI, from the repo folder:
`gh variable set NAME --body "value"` and `gh secret set NAME < file`.

### 1. Website (GitHub Pages, free)

The site is `site/`, published by `scripts/deploy-site` to the `gh-pages` branch of the public
releases repo and served by GitHub Pages at **https://nitnotch.nahom.no**. DNS: at Domeneshop,
nahom.no has a CNAME record `nitnotch` → `nahom101-1.github.io`. Its download buttons link to the
newest release, so a release only needs `scripts/deploy-site` to show the new version number.

Visitor counts: Cloudflare → Web Analytics → nitnotch.nahom.no (the beacon is in the pages).

Updates don't depend on the site: every build, beta or paid, reads its update feed from
`appcast.xml` in the releases repo.

### 2. Automatic updates (Sparkle)

The key pair already exists. The private key is in your login Keychain ("Private key for signing
Sparkle updates"); the public key is `SJ/2jY1WU4+m0QLtqxG8p1pFd9MaWhwGT4B6nlxELvk=`.

```sh
gh variable set NITNOTCH_SPARKLE_PUBLIC_KEY --body "SJ/2jY1WU4+m0QLtqxG8p1pFd9MaWhwGT4B6nlxELvk="
BIN=dist/DerivedData/SourcePackages/artifacts/sparkle/Sparkle/bin   # after one scripts/release.sh
$BIN/generate_keys -x /tmp/sparkle.key && gh secret set SPARKLE_PRIVATE_KEY < /tmp/sparkle.key && rm /tmp/sparkle.key
```

**Back up the private key** (for example in a password manager). Losing it means installed copies
can't verify future updates.

### 3. The rest

| Name | Kind | Value |
|---|---|---|
| `NITNOTCH_TELEMETRY_APP_ID` | variable | TelemetryDeck app ID (optional) |
| `NITNOTCH_FEEDBACK_URL` | variable | the deployed feedback worker (`server/feedback-worker`) |

### 4. Signing and notarisation (Apple Developer ID, $99/year)

Without it, builds are ad-hoc signed: they work, but every new user must allow the app in System
Settings → Privacy & Security, and macOS asks again for Keychain/Bluetooth access after each
update. With it:

| Name | Kind | Value |
|---|---|---|
| `NITNOTCH_SIGN_IDENTITY` | variable | `Developer ID Application: Your Name (TEAMID)` |
| `NITNOTCH_TEAM_ID` | variable | your Team ID |
| `DEVELOPER_ID_P12` | secret | `base64 -i DeveloperID.p12` of the exported certificate |
| `DEVELOPER_ID_P12_PASSWORD` | secret | the export password |
| `NOTARY_APPLE_ID` | secret | your Apple ID email |
| `NOTARY_PASSWORD` | secret | an app-specific password from appleid.apple.com |

## What each workflow does

- **CI** (`.github/workflows/ci.yml`): builds and runs the tests on pull requests, or on request
  (Actions → CI → Run workflow). Not on every push: on a private repo macOS minutes count ten times.
- **Release** (`release.yml`): runs on a `vX.Y.Z` tag. It checks the tag matches the project version,
  builds with `scripts/release.sh`, creates the GitHub release (DMG and a fixed-name `NitNotch.dmg`), deploys `site/` with the downloads to Cloudflare Pages, and commits the new `appcast.xml`.
- **Website** (`site.yml`): when `site/` changes on `main`, redeploys the site together with the latest
  release's downloads, so editing the page never takes the DMG offline.

NitNotch is free software under the GPL-3.0 (see `LICENSE`); the source is this repo.
