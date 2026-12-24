# Phase 8.6 — Flutter Android Production Build & Release Guide

This guide documents the production Android release configuration, signing setup, verified build commands, secure keystore backup policy, and physical device QA checklist for **Cadence AI Music**.

---

## 1. Android Release Configuration Summary

| Setting | Value | Source |
| --- | --- | --- |
| **App Display Name** | `Cadence AI` | `android/app/src/main/AndroidManifest.xml` (`android:label`) |
| **Application ID** | `com.cadenceai.music` | `android/app/build.gradle.kts` |
| **Version Name / Code** | `1.0.0` / `1` (`1.0.0+1`) | `pubspec.yaml` |
| **Flutter / Dart SDK** | Flutter `3.50.3` (stable) / Dart `3.14.3` | Local toolchain |
| **Launcher Icon** | `@mipmap/ic_launcher` (`mdpi`–`xxxhdpi`) | `android/app/src/main/res/mipmap-*/ic_launcher.png` |
| **Transport Security** | HTTPS-only (`cleartextTrafficPermitted="false"`) | `android/app/src/main/res/xml/network_security_config.xml` |
| **Backup Flag** | `android:allowBackup="false"` | `AndroidManifest.xml` |
| **Background Audio** | `AudioService` (`foregroundServiceType="mediaPlayback"`) + `MediaButtonReceiver` | `AndroidManifest.xml` |
| **Permissions** | `INTERNET`, `WAKE_LOCK`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`; point-of-use optional: `POST_NOTIFICATIONS`, `RECORD_AUDIO`, `READ_MEDIA_AUDIO`, `READ_EXTERNAL_STORAGE (maxSdkVersion=32)` | `AndroidManifest.xml` |

---

## 2. Production Build Commands

Replace `https://cadence-ai-music.onrender.com` with your final deployed Render HTTPS URL if different. Local development (`flutter run`) continues using `CADENCE_ENV=development` (`http://127.0.0.1:8080`) unchanged.

```bash
# 1. Signed Release APK (direct device installation & testing)
flutter build apk --release \
  --dart-define=CADENCE_ENV=production \
  --dart-define=CADENCE_API_BASE_URL=https://cadence-ai-music.onrender.com

# 2. Signed Release AAB (Google Play Store distribution)
flutter build appbundle --release \
  --dart-define=CADENCE_ENV=production \
  --dart-define=CADENCE_API_BASE_URL=https://cadence-ai-music.onrender.com
```

### Expected Output Paths
- **Release APK:** `cadence_ai/build/app/outputs/flutter-apk/app-release.apk`
- **Release AAB:** `cadence_ai/build/app/outputs/bundle/release/app-release.aab`

---

## 3. Release Signing & Keystore Backup Policy

- `android/app/build.gradle.kts` reads signing credentials exclusively from `android/key.properties` and **never** falls back to debug signing for release builds.
- `.gitignore` excludes `android/key.properties`, `*.jks`, `*.keystore`, `*.pem`, and `*.key` from Git.
- **Secure Keystore Backup Checklist:**
  1. Back up the `.jks` keystore file and its `storePassword`, `keyPassword`, and `keyAlias` in an encrypted password manager and an offline encrypted backup (losing the upload key prevents future updates on Google Play unless Play App Signing reset is requested).
  2. Never email, chat, or commit the keystore or `android/key.properties`.
  3. Enable **Google Play App Signing** when uploading the first `.aab` to Google Play Console.

---

## 4. Physical Android Device Release QA Checklist

Install `app-release.apk` on a real Android device (`adb install -r build/app/outputs/flutter-apk/app-release.apk` or direct APK install) after the Render backend is live, and verify:

- [ ] Fresh installation (clean install, launcher icon displays Cadence AI logo, splash → welcome flow)
- [ ] Registration & Login (HTTPS request to Render backend, no cleartext errors)
- [ ] Session persistence across force-close & reopen (returns directly to authenticated Home)
- [ ] Backend connectivity on **mobile data** and on **Wi-Fi**
- [ ] Music library & local audio scanning (`READ_MEDIA_AUDIO` runtime permission prompt)
- [ ] Online music (Jamendo trending, search, genres, streaming)
- [ ] Background playback, notification controls, and lock-screen controls (play/pause, next/previous, seek)
- [ ] Lyrics retrieval / display & AI Assistant (conversations, recommendations, mood discovery)
- [ ] Playlist create / edit / delete operations & Logout (clears secure keystore session)
- [ ] Release quality: fast cold startup, zero crashes, responsive scrolling, graceful audio-focus interruption & offline error handling
