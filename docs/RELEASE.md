# Releasing Spotly

## Before anything else: the signing key

`flutter build apk --release` **fails on purpose** until you do this:

```
No release keystore. Create android/key.properties (see docs/RELEASE.md).
Refusing to sign a release build with the debug key.
```

That refusal is deliberate. The Flutter template silently signs release builds with the *debug*
keystore, which produces an APK that installs, runs, and looks completely finished — and which the
Play Store rejects. Worse, if a debug-signed build ever does reach a device, no correctly signed
build can update it afterwards; the only fix is uninstalling.

### Create the keystore

**Do this yourself. Nobody else should ever see these passwords, including anyone helping you build
the app.** They cannot be recovered, and losing them means you can never ship an update to an app
already on the Play Store — you would have to publish under a new listing and lose every install.

```bash
keytool -genkey -v -keystore spotly-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias spotly
```

Keep `spotly-release.jks` somewhere backed up and **outside this repository**.

### Point the build at it

Create `android/key.properties`:

```properties
storePassword=<the password you chose>
keyPassword=<the key password you chose>
keyAlias=spotly
storeFile=<absolute path to spotly-release.jks>
```

`android/.gitignore` already excludes `key.properties`, `*.jks` and `*.keystore`. Check `git status`
before every commit anyway — a leaked signing key cannot be rotated the way a password can.

## Build

```bash
flutter build appbundle --release --dart-define-from-file=env.json
```

An **App Bundle**, not an APK: the Play Store requires it, and it ships each device only the
density and ABI it needs.

`--dart-define-from-file=env.json` is not optional. `env.json` carries the Supabase URL and
publishable key and is gitignored; without it the app builds and then cannot sign anyone in.

Release builds run with R8 (`isMinifyEnabled`), so `android/app/proguard-rules.pro` matters —
`flutter_local_notifications` resolves callbacks by reflection and is kept there explicitly.

## Before submitting

- [ ] `flutter analyze` clean, `flutter test` green
- [ ] Bump `version:` in `pubspec.yaml` — the Play Store refuses a `versionCode` it has seen
- [ ] Install the **release** build on a real device and sign in. Release differs from debug in
      ways that matter: R8 strips code, and the Google sign-in flow checks the signing certificate,
      so a wrong key shows up here and nowhere earlier
- [ ] Walk the four tabs, publish one discovery, confirm one sighting
- [ ] Turn on "Remove animations" in developer options and walk it again
- [ ] Check the launcher icon and that the app name reads **Spotly**

## Store listing assets

- `assets/brand/icon-512.png` — the 512×512 the listing requires
- Screenshots: at least two, from a real device rather than the emulator

## Not ready yet

Nothing in the app syncs. Every discovery lives only on the phone that made it, and the friends
in the app are seeded rows rather than real people. Shipping before Phase 8 means shipping an app
where losing a phone loses everything on it, and where the social half of the premise does not
work. That is a product decision, not a technical one, but it should be a deliberate one.
