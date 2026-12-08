# Releasing Gauge

Releases are built by `.github/workflows/release.yml` when a `v*` tag is pushed. Each
release has two assets:

- `Gauge-X.Y.Z.dmg`: the app, ad-hoc signed ("unsigned": no Developer ID, not notarized).
- `appcast.xml`: the Sparkle feed. The feed and the `.dmg` are both signed with the
  project's EdDSA (Ed25519) key.

The workflow has two jobs. `build` checks out without saving credentials, builds, signs
and uploads the files with a read-only token; only it sees the signing secret. `publish`
holds the only write token and just runs `gh release create`. Actions are pinned to
commit SHAs.

## 1. One-time setup

Do these once, before the first release. The workflow refuses to run until they are done.

1. **Make a signing key.** Download `Sparkle-2.10.1.tar.xz` from
   [Sparkle's releases](https://github.com/sparkle-project/Sparkle/releases/tag/2.10.1)
   and run `bin/generate_keys`. It stores the private key in your login Keychain and
   prints the public key.
2. **Give the private key to GitHub Actions**, without leaving a copy on disk:

   ```sh
   bin/generate_keys -x private.key
   gh secret set SPARKLE_ED_PRIVATE_KEY < private.key
   rm -P private.key
   ```

3. **Put the public key in the app.** Paste it into `SUPublicEDKey` in
   `App/Gauge/Info.plist`, replacing `REPLACE_WITH_SPARKLE_PUBLIC_ED_KEY`.
4. **Replace `OWNER`** with the GitHub account that hosts the repository in:
   - `UpdateConfiguration.feedURLString` (`App/Gauge/Updates/UpdateConfiguration.swift`),
   - `PRODUCT_BUNDLE_IDENTIFIER` (both configurations of the `Gauge` and `GaugeTests`
     targets in `App/Gauge.xcodeproj`),
   - `AboutPane.sourceURL` (`App/Gauge/AboutPane.swift`).

Until steps 3 and 4 are done, a build never starts Sparkle: it makes no update requests,
and Settings → General → Updates says "Updates aren't set up in this build."

## Before the first public release

Work through this list once, after the one-time setup above and before pushing the first
`v*` tag.

- [ ] **Signing key.** Steps 1–3 above are done: the EdDSA key pair exists, the private key
      is in the login Keychain and backed up (section 3), `SPARKLE_ED_PRIVATE_KEY` is set,
      `private.key` was removed with `rm -P`, and `SUPublicEDKey` holds the public key.
- [ ] **OWNER replaced** everywhere listed in step 4, and
      `grep -rn OWNER App .github docs README.md` shows nothing left that should change.
- [ ] **Protect `v*` tags.** Add a tag ruleset (Settings → Rules → Rulesets) for `v*` that
      allows only maintainers to create, update or delete matching tags, since pushing one
      publishes a release.
- [ ] **Add a `release` environment with a required reviewer.** Create it under
      Settings → Environments, add at least one required reviewer, move the
      `SPARKLE_ED_PRIVATE_KEY` secret from the repository into that environment, and add
      `environment: release` to the `build` job in `release.yml` (the only job that uses the
      secret). A release then waits for a maintainer's approval before the key is exposed.
- [ ] **Actions pinned.** Every `uses:` in `.github/workflows/` points at a commit SHA with
      its version in a comment (`ci.yml` and `release.yml` both pin `actions/checkout` to
      `3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1`).
- [ ] **macOS 14 and 15 pass.** Install a Release build in a macOS 14 (Sonoma) VM and a
      macOS 15 (Sequoia) VM. Open every dropdown and every Settings page, try each menu bar
      style, and check the °C/°F switch. Hardware-only items (sensors, battery) will be
      unavailable in a VM; check that they stay hidden and nothing crashes.
- [ ] **VoiceOver on screen.** With VoiceOver on, move through every menu bar item (title
      and live value), every dropdown (header, tiles, charts, rows) and every Settings
      page, and check that each control is announced with a sensible label.
- [ ] **Disabled dimming.** Check that disabled controls look dimmed and can't be changed:
      the Updates controls and About's "Check for Updates…" in an unconfigured build, an
      item's warning threshold slider while its warning is off, and dropdown tiles while
      their data is unavailable.
- [ ] **Location prompt.** On a Mac that has never granted Gauge Location access, turn on
      Network → "Show Wi-Fi network name". macOS must show the Location prompt with the
      `NSLocationUsageDescription` text, the network name must appear once allowed, and
      nothing must prompt while the setting is off.

## 2. Making a release

1. Move the `[Unreleased]` entries in `CHANGELOG.md` under the new version and commit.
2. Tag and push:

   ```sh
   git tag vX.Y.Z && git push --tags
   ```

Push one tag at a time and let its release finish first. Releases run one at a time, and
GitHub keeps only the newest waiting run, so tags pushed together can be skipped or get
build numbers out of order.

A tag with a suffix (`v1.2.0-beta.1`) is published like any other release: a normal
GitHub release marked "latest", so everyone on the update feed is offered it. Don't mark a
release as a prerelease on GitHub: "latest" skips prereleases, so the feed would keep
serving the release before it (and return 404 if there is none). Gauge has one update
channel; a separate beta channel would need its own feed.

The workflow sets `CFBundleShortVersionString` from the tag and `CFBundleVersion` from
`github.run_number`. Sparkle compares `CFBundleVersion`.

**Never rename or recreate `release.yml`.** `github.run_number` restarts at 1 for a new
workflow file, and Sparkle would then treat every later release as older than the
installed one.

### The installer window

The `.dmg` opens in a Finder window that says "Drag Gauge to Applications", with the Gauge
icon, an arrow and the Applications folder. Its files are in `scripts/dmg/`:

- `background.png` and `background@2x.png`: the picture behind the icons. They are drawn
  by `make-background.swift`; after changing the design run
  `swift scripts/dmg/make-background.swift` from the repository root and commit both.
- `settings.py`: window size, icon size and positions, for
  [dmgbuild](https://github.com/dmgbuild/dmgbuild), which writes the window's `.DS_Store`
  without scripting Finder. The icon positions must match the arrow in the picture.
- `requirements.txt`: dmgbuild and its dependencies, pinned by hash.

To try it locally (Python 3.11 or later):

```sh
python3 -m venv /tmp/dmgbuild
/tmp/dmgbuild/bin/pip install --only-binary=:all: --require-hashes -r scripts/dmg/requirements.txt
/tmp/dmgbuild/bin/dmgbuild -s scripts/dmg/settings.py -D app=path/to/Gauge.app Gauge /tmp/Gauge.dmg
```

Finder colours the two icon names from the Mac's Light or Dark setting, not from the picture,
so in Dark mode they are white on the light background. Everything else is in the picture.

## 3. The signing key

- The private key never enters the repository. It lives in your Keychain and in the
  `SPARKLE_ED_PRIVATE_KEY` secret only.
- **Back up the Keychain item** (`generate_keys -x` to an encrypted backup). If the key is
  lost, existing installs can never be updated again: they accept only updates signed by
  the key whose public half they ship with.
- If the key leaks, generate a new one and publish a release signed with the old key that
  carries the new public key, then rotate the secret.

## 4. The update feed

The app reads `https://github.com/keval6706/gauge/releases/latest/download/appcast.xml`. GitHub
redirects `releases/latest/download/` to the newest non-prerelease, so each release only
uploads its own `appcast.xml`, which lists that release alone.

Info.plist sets `SURequireSignedFeed`, so Sparkle rejects an appcast without a valid
signature, and `SUVerifyUpdateBeforeExtraction`, so it checks the archive's signature
before unpacking it. It does not set `SUFeedURL` (the feed is
`UpdateConfiguration.feedURLString`, in one place), `SUEnableAutomaticChecks` (Sparkle asks
for consent on the second launch) or `SUEnableSystemProfiling` (a check sends nothing beyond
the appcast request).

## 5. Library validation (temporary)

The app is ad-hoc signed with the hardened runtime, so neither it nor the embedded
`Sparkle.framework` has a Team ID, and library validation refuses to load the framework
("mapping process and mapped file (non-platform) have different Team IDs").
`App/Gauge/Gauge.entitlements` therefore sets
`com.apple.security.cs.disable-library-validation`.

This is a real weakening: with library validation off, any unsigned library can be loaded
into Gauge, and code loaded that way runs with Gauge's permissions, including its Location
grant and anything else the user has approved for it. **Remove that entitlement when
Developer ID signing arrives**: app and framework will then share a Team ID and library
validation can stay on.

The workflow's smoke launch (step "Check the bundle") fails the release if Sparkle stops
loading.

## 6. Later: Developer ID and notarization

Signing with a Developer ID certificate and notarizing the `.dmg` is a later, additive
change (spec §12.2): add the certificate and notarization credentials as secrets, sign in
the Build step, notarize and staple the `.dmg`, and remove the library-validation
entitlement above. The Sparkle key and feed stay as they are.

The certificate carries the Apple account's legal name, and macOS shows that name to users,
for example in the notice it shows when Launch at login is turned on. Sign only with an
account whose legal name should appear on Gauge, such as an individual account in the
maintainer's own name. Until then, releases stay unsigned.
