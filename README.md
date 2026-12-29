# ClearLane: Arrow Jam Puzzle

Global hybrid-casual 2D puzzle game built with **Flutter + Flame** (`v1.5.2+9`, targeting Android API 36 / minSdk 23).

## Repository Layout

- `lib/` — Application source (`core/`, `game/`, `l10n/`, `services/`, `ui/`, `main.dart`)
- `android/` — Version-controlled Android project (`com.balaji.clearlane`, API 36, Dark Sapphire `#13265C` splash, `android:allowBackup="false"`)
- `android_icons_res/` — Adaptive launcher icon source mipmaps
- `assets/audio/` — Game SFX (44.1 kHz) and looping ambient music
- `assets/fonts/` — Bundled `Lato` fonts (Regular 400, Bold 700, Black 900)
- `docs/` — Static legal & support pages (`index.html`, `privacy.html`, `terms.html`, `delete-account.html`, `app-ads.txt` placeholder)
- `test/` — Automated puzzle generator, solver, save preservation, l10n, RTL, contrast, and responsive UI tests
- `.github/workflows/build.yml` — Read-only Android CI pipeline (locked pub get, `flutter analyze`, `flutter test`, APK & AAB build)

## Local / Cloud Commands

```bash
flutter pub get --enforce-lockfile
flutter analyze --no-fatal-infos
flutter test
flutter build apk --release
flutter build appbundle --release
```

### Build Flags
- `--dart-define=ENABLE_TIER_PREVIEW=true` — Enables the testing-only Free / Ad-Free / VIP tier preview switcher in the Theme Shop (also enabled automatically in debug builds; disabled in production release builds by default).

## Android CI & Play Store Signing

Pushing or opening a pull request against `main` runs **ClearLane Android CI Build**:
1. Installs pinned dependencies (`pubspec.lock`).
2. Runs `flutter analyze --no-fatal-infos` and `flutter test`.
3. Checks signing secrets (`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_PASSWORD`, `ANDROID_KEY_ALIAS`):
   - **All 4 set:** signs release APK & AAB with your upload keystore, verifies both with `jarsigner -verify`, and uploads `ClearLane-release-apk` / `ClearLane-release-aab`.
   - **None set:** uploads clearly labeled `ClearLane-debug-signed-test-apk` / `ClearLane-debug-signed-test-aab`.
   - **Partial set:** fails immediately so misconfigured builds are never mistaken for Play Store releases.

> AdMob and Google Play Billing are intentionally deferred and not integrated in this phase.
