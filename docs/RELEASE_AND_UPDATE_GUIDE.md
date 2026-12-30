# BEYOND 11 — Official Release & Future Update Guide

## 1. Project Release Prerequisites
- Flutter SDK (Dart `^3.14.4` as configured in `pubspec.yaml`)
- Android SDK + Java 17 (`keytool` available on `PATH`)
- macOS with Xcode 15+ and an Apple Developer Program account (for iOS TestFlight / App Store builds)
- `.env.json` configured with production Supabase `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, and `UPDATE_METADATA_URL` (never commit secrets or service-role keys).

## 2. Original Logo & Branding Assets
- Source crest logo: `assets/images/beyond11_logo.jpg` (`800x800` BEYOND 11 Cricket Club circular crest)
- Brand palette: Midnight Navy `#101D32` (`android/app/src/main/res/values/colors.xml`), Championship Gold `#C6A15B`

## 3. Splash-Screen Configuration
- **Android**:
  - `android/app/src/main/res/drawable/launch_background.xml`
  - `android/app/src/main/res/drawable-v21/launch_background.xml`
  - `android/app/src/main/res/drawable-nodpi/splash_logo.png`
  - Uses `@color/beyond_navy` (`#101D32`) background with centered BEYOND 11 crest.
- **iOS**:
  - `ios/Runner/Base.lproj/LaunchScreen.storyboard`
  - `ios/Runner/Assets.xcassets/LaunchImage.imageset/` (`LaunchImage.png`, `LaunchImage@2x.png`, `LaunchImage@3x.png`)

## 4. Android Application Icon Configuration
- Adaptive icon descriptors:
  - `android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml`
  - `android/app/src/main/res/mipmap-anydpi-v26/ic_launcher_round.xml`
- Adaptive foreground layers (`62%` safe zone): `android/app/src/main/res/drawable-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher_foreground.png`
- Legacy launcher icons: `android/app/src/main/res/mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher.png`

## 5. iOS Application Icon Configuration
- Asset catalog: `ios/Runner/Assets.xcassets/AppIcon.appiconset/` (`Contents.json` + all opaque RGB PNG sizes on `#101D32` Midnight Navy).

## 6. Android APK Build Command (Direct Team Distribution)
```powershell
flutter build apk --release --dart-define-from-file=.env.json
```
Output: `build/app/outputs/flutter-apk/app-release.apk`

## 7. Android AAB Build Command (Google Play)
```powershell
flutter build appbundle --release --dart-define-from-file=.env.json
```
Output: `build/app/outputs/bundle/release/app-release.aab`

## 8. Signing-Key Creation & Backup
- Android application ID: `com.beyond11.beyond_11` (`android/app/build.gradle.kts`)
- Signing config reads `android/key.properties` (gitignored) pointing to an external keystore outside the repository (e.g. `C:\Users\Aravind\.beyond11\beyond11-release.jks`).
- Create a new keystore (only once for initial release):
  ```powershell
  keytool -genkey -v -keystore "$env:USERPROFILE\.beyond11\beyond11-release.jks" -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 -alias beyond11
  ```
- **Backup**: Store `beyond11-release.jks`, alias, store password, key password, and SHA-256 fingerprint in an encrypted password manager and offline encrypted backup. Never commit `.jks` or `key.properties` to GitHub.
- **Critical**: Every future GitHub APK update **must** be signed with the exact same keystore so players can update without uninstalling.

## 9. Version-Number Update Procedure
Update `version:` in `pubspec.yaml` before every release:
```yaml
version: 1.0.1+2  # versionName = 1.0.1, versionCode = 2
```
Always strictly increment the `+N` (`versionCode`) integer for every new release.

## 10. GitHub Release Creation
1. Tag the release commit (`v1.0.1`).
2. In GitHub → **Releases** → **Draft a new release**, select tag `v1.0.1` and add concise release notes.

## 11. APK Upload Process
Rename `build/app/outputs/flutter-apk/app-release.apk` to `beyond11-v1.0.1-release.apk` and attach it as a binary asset to the GitHub Release, then click **Publish release**.

## 12. Remote Version Metadata Configuration
Update `release/version.json` on the default branch so the public `UPDATE_METADATA_URL` (e.g. `https://raw.githubusercontent.com/<OWNER>/<REPO>/main/release/version.json`) serves:
- `latestVersionName`
- `latestVersionCode`
- `minSupportedVersionCode`
- `mandatory` / `mandatoryReason`
- `apkUrl` (permanent GitHub Release asset URL)
- `releaseNotes`

## 13. Android Update-Check Process
- Implemented in `lib/core/updates/app_update_service.dart` and `lib/core/updates/app_update_dialog.dart`.
- Triggered asynchronously after the first frame in `PlayerShellScreen` and `AdminShellScreen` without blocking startup or interrupting active live scoring (`isLiveScoringActive`).
- Compares `latestVersionCode > installed.versionCode` reliably and handles offline/timeout errors silently.

## 14. Android APK Download & Installation Workflow
1. User taps **Update Now** in `AppUpdatePromptDialog`.
2. `AppUpdateService.downloadAndInstallApk` streams the APK to `cache/updates/` with live progress.
3. Native `MainActivity.kt` (`com.beyond11.beyond_11/updater`) verifies the downloaded APK's package ID (`com.beyond11.beyond_11`) and signing certificate SHA-256 against the installed app.
4. If `canRequestPackageInstalls()` is false, the app guides the user to Android's **Install unknown apps** setting for BEYOND 11.
5. Otherwise, `FileProvider` (`${applicationId}.fileprovider`, `android/app/src/main/res/xml/file_paths.xml`) opens Android's system PackageInstaller (`ACTION_VIEW`) for user confirmation.

## 15. Google Play Release Process
- When `installerPackageName == "com.android.vending"`, `AppUpdateService` selects `DistributionChannel.googlePlay` and directs users to Google Play (`openPlayStore`) instead of downloading GitHub APKs.
- Upload `build/app/outputs/bundle/release/app-release.aab` to Google Play Console (Internal Testing → Closed Testing → Production).

## 16. iOS TestFlight Process (macOS + Xcode Required)
1. Confirm `PRODUCT_BUNDLE_IDENTIFIER = com.beyond11.beyond11` in `ios/Runner.xcodeproj/project.pbxproj` and `CFBundleDisplayName = BEYOND 11` in `ios/Runner/Info.plist`.
2. On macOS, run:
   ```bash
   flutter build ipa --release --dart-define-from-file=.env.json
   ```
3. Open `build/ios/archive/Runner.xcarchive` in Xcode Organizer → **Distribute App** → **TestFlight & App Store** → upload to App Store Connect.
4. Invite BEYOND 11 players as TestFlight testers.

## 17. iOS App Store Process
1. Complete App Store Connect metadata, screenshots, privacy details, and App Review notes.
2. Select the verified TestFlight build and submit for App Store Review.

## 18. APNs Configuration (iOS Push Notifications)
1. In Apple Developer Portal → **Keys**, create an **APNs Auth Key (`.p8`)** and note Key ID + Team ID.
2. Upload the `.p8` key to Firebase Cloud Messaging (Project Settings → Cloud Messaging → Apple app configuration).
3. In Xcode → **Signing & Capabilities**, enable **Push Notifications** and **Background Modes → Remote notifications** (already declared in `ios/Runner/Info.plist`).

## 19. Update Troubleshooting
- **"Signing certificate mismatch"**: The uploaded APK was signed with a different keystore than the installed app. Rebuild using `beyond11-release.jks`.
- **Installer does not open**: On Android 8+, ensure **Settings → Apps → BEYOND 11 → Install unknown apps** is allowed.
- **No update prompt**: Verify `UPDATE_METADATA_URL` in `.env.json` and confirm `latestVersionCode > versionCode` in `release/version.json`.

## 20. Recovery & Rollback Procedures
- Keep previous GitHub Releases and APKs published so admins can re-point `release/version.json` to a prior stable version if a regression is discovered.
- **Never** run destructive database resets as part of an app update; all Supabase migrations must remain additive and backward-compatible.
