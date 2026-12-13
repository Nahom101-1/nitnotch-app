# Releasing NitNotch

A release is one command and one push. GitHub Actions does the rest: builds the app, signs it,
notarises it (with a Developer ID), makes the DMG, signs the update, packs the source, creates the
GitHub release and publishes the website with the downloads on Cloudflare Pages.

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

## One-time setup

Set these once. Values marked *variable* go in GitHub → Settings → Secrets and variables → Actions
→ **Variables**; *secret* goes under **Secrets**. With the GitHub CLI, from the repo folder:
`gh variable set NAME --body "value"` and `gh secret set NAME < file`.

### 1. Website and downloads (Cloudflare Pages, free)

1. Create a Cloudflare account, then Workers & Pages → Create → Pages → "Direct Upload", with a
   project named e.g. `nitnotch` (it becomes `https://nitnotch.pages.dev`; add your own domain later).
2. Create an API token: My Profile → API Tokens → "Edit Cloudflare Workers" template, or a custom
   token with **Account → Cloudflare Pages → Edit**.
3. Set:
   - *secret* `CLOUDFLARE_API_TOKEN`: the token.
   - *secret* `CLOUDFLARE_ACCOUNT_ID`: shown on the Cloudflare dashboard's right side.
   - *variable* `CLOUDFLARE_PAGES_PROJECT`: `nitnotch`.
   - *variable* `NITNOTCH_SITE_URL`: `https://nitnotch.pages.dev`. Installed apps check
     `<site>/appcast.xml` for updates, so pick this before the first public release.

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

### 3. Selling (Polar) and the rest

| Name | Kind | Value |
|---|---|---|
| `NITNOTCH_POLAR_ORG_ID` | variable | Polar → Settings → General |
| `NITNOTCH_CHECKOUT_URL` | variable | the checkout link (`https://buy.polar.sh/polar_cl_…`) |
| `NITNOTCH_PORTAL_URL` | variable | `https://polar.sh/nitnotch/portal` |
| `NITNOTCH_TELEMETRY_APP_ID` | variable | TelemetryDeck app ID (optional) |
| `NITNOTCH_FEEDBACK_URL` | variable | the deployed feedback worker (`server/feedback-worker`) |

Also put the checkout link in `site/app.js` (`CONFIG.buy`) so the website's Buy buttons show.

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
  builds with `scripts/release.sh`, creates the GitHub release (DMG, a fixed-name `NitNotch.dmg`, and the
  source zip), deploys `site/` with the downloads to Cloudflare Pages, and commits the new `appcast.xml`.
- **Website** (`site.yml`): when `site/` changes on `main`, redeploys the site together with the latest
  release's downloads, so editing the page never takes the DMG offline.

The source zip on the website is what GPL-3.0 requires buyers to be able to get. It's published even
while the GitHub repo is private.
