# Release

1. Raise `VERSION`, add the entry to `CHANGELOG.md`, commit.
2. `NOTARY_PROFILE=<name> scripts/release.sh`: both architectures, hardened runtime, signed timestamp, upload to Apple's
   notary service, ticket attached to the app, checked with `spctl`. Result: `build/release/Espresso.zip`.
3. `scripts/install-local.sh build/app.noindex/Espresso.app` installs exactly that bundle.
4. Tag it: `git tag v<version> && git push origin main v<version>`.
5. Only on the owner's word, publish:
   `gh release create v<version> build/release/Espresso.zip build/release/checksums.txt --title "Espresso <version>"`.
   The zip keeps the same name in every release, so one address always gives the newest:
   `https://github.com/mgamadeus/espresso/releases/latest/download/Espresso.zip` (linked in README.md).
6. Check it: download from that address, unpack, `spctl --assess --type execute --verbose=2 Espresso.app`.

Signing needs a "Developer ID Application" identity in the keychain, the notary service an App Store Connect key stored as a
`notarytool` profile. The names on this Mac are in `CLAUDE.local.md`.

| Problem | |
|---|---|
| status `Invalid` | the script prints Apple's log; usually a missing hardened runtime or timestamp |
| "No Keychain password item found" | the profile is missing: the owner stores it, `CLAUDE.local.md` says how |
| the old icon still shows | macOS caches icons; log out and in |
| `actool`: "output directory does not exist" | its background service resolves relative paths against an old folder; `build-app.sh` passes absolute ones |
| the build stops without a message | read `build/icon/actool.plist` |
