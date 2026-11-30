# M228 — App flavors: Roavvy Dev and Roavvy (prod)

**Phase:** Dev/Prod environments (M227–M233, ADR-187)
**Depends on:** M227 (config files); code scaffolding can start in parallel
**Parallel:** Wave 1–2
**Status:** Todo
**Size:** M

---

## Scope

- **Flutter flavors `dev` and `prod`:**
  - iOS schemes and xcconfigs `Dev`/`Prod` × Debug/Release/Profile;
  - Android `productFlavors`;
  - bundle/application ID `com.roavvy.dev` vs `com.roavvy.prod`;
  - display name "Roavvy Dev", plus an app icon with a DEV badge.
- **Firebase config per flavor:**
  - `flutterfire configure` writes `lib/firebase/firebase_options_dev.dart` and `_prod.dart`;
  - an iOS build phase copies `GoogleService-Info-{flavor}.plist`;
  - Google/Facebook URL schemes and the Apple sign-in service ID come from per-flavor xcconfig.
- **`AppEnv`** (`lib/core/env/app_env.dart`), from `--dart-define=ROAVVY_ENV=dev|prod` matching the flavor. It holds the Firebase options, the environment name and the `isProd` flag.
- **Guard:** a release build fails fast if the flavor and `ROAVVY_ENV` disagree, or if prod is built without `--flavor prod`.
- **Default:** `flutter run` uses the dev flavor (VS Code `launch.json` + a README section). Prod runs are explicit: `flutter run --flavor prod -t lib/main.dart --dart-define=ROAVVY_ENV=prod`.
- **Dev builds only:** a small "DEV" banner/watermark, and Settings → About shows the environment and project ID.
- Existing dart-defines (`ROAVVY_COMMERCE` etc.) are unchanged. Tests pass in both flavors.

## Definition of done

- [ ] Roavvy Dev and the live Roavvy install side by side on one phone, each talking only to its own project (verified by the About screen and Firestore writes).

## As built (2026-11-29) — status: built; dev wired to roavvy-dev

**Flavors**

| | dev | prod |
|---|---|---|
| iOS scheme / configs | `dev` → `Debug-dev`, `Release-dev`, `Profile-dev` | `prod` → `*-prod` |
| Bundle / application id | `com.roavvy.dev` | `com.roavvy.prod` |
| Name, icon | "Roavvy Dev", `AppIcon-dev` (orange DEV band) | "Roavvy", `AppIcon` |
| URL scheme | `roavvy-dev` | `roavvy` |
| Firebase | `roavvy-dev` | `roavvy-prod` |
| Facebook login | hidden (not set up on roavvy-dev) | shown |

- **Unchanged `Runner` scheme:** `Debug`/`Release`/`Profile`, and `flutter run` without `--flavor`, still build the **prod** app, so an Xcode archive of `Runner` stays the live app. `Flutter/Debug.xcconfig` and `Release.xcconfig` now include `config/prod.xcconfig`, which sets `FLAVOR=prod`.
- **Per-flavor settings** live in `ios/config/{dev,prod}.xcconfig`: `FLAVOR`, bundle id, display name, app icon, URL scheme and `GOOGLE_REVERSED_CLIENT_ID`. `Info.plist` uses `$(APP_DISPLAY_NAME)`, `$(GOOGLE_REVERSED_CLIENT_ID)` and `$(APP_URL_SCHEME)`.
- **GoogleService-Info.plist** is no longer a bundled resource. The build phase **Copy GoogleService-Info.plist** (`ios/scripts/copy_google_service_info.sh`) copies `ios/config/<FLAVOR>/GoogleService-Info.plist`, and it is git-ignored.
  - The script refuses a plist whose `BUNDLE_ID` differs from the build.
  - Prod fails if the file is missing; dev warns until M227.
  - Prod falls back to the old `ios/Runner/` location, with a warning.
- **Entitlements:** one shared `Runner.entitlements` (Sign in with Apple, App Attest production). Both bundle IDs have both capabilities.
- **Android:** `productFlavors` `dev`/`prod` (dimension `env`), with the label from `manifestPlaceholders`. `google-services.json` moved to `src/prod/`. The google-services plugin is not applied, because Firebase options come from Dart.
- **Dart:**
  - `lib/core/env/app_env.dart` (`AppEnv.current`, `resolve`):
    - `ROAVVY_ENV` and the flavor must agree;
    - a release build with neither is refused;
    - debug with neither defaults to dev.
  - `lib/firebase/firebase_options_prod.dart` is the old `firebase_options.dart`.
  - `firebase_options_dev.dart` holds the real roavvy-dev values from M227:
    - iOS `1:418872422426:ios:c9182265c3d600ac24a1a3`;
    - Android `…:android:5c057d163a1af6a824a1a3`;
    - Web `…:web:ab35d57a5394702524a1a3`;
    - bucket `roavvy-dev.firebasestorage.app`.

    It is hand-written in FlutterFire format.
  - The dev `REVERSED_CLIENT_ID` (`com.googleusercontent.apps.418872422426-4n2gnsjrrp5tq8meh3nrerebbk0crojk`) is in `ios/config/dev.xcconfig`.
  - The dev `google-services.json` is committed under `src/dev/`, as prod's is. The iOS plist stays git-ignored.
  - `AppEnv.supportsFacebookLogin` hides the Facebook button in dev.
  - `EnvBanner` draws an orange DEV ribbon on every screen of the dev app.
  - Settings → Privacy & account → **About → Environment** shows the env and project ID (non-prod builds and debug prod builds).
  - The deep-link scheme and Shopify `return_to` follow `AppEnv.current.urlScheme`.
  - Entrypoints `main.dart` and `main_studio_v2.dart` use `AppEnv`. `main_mockup_lab.dart` has no Firebase.
- **Tooling:**
  - `scripts/run-dev.sh` and `.vscode/launch.json` (Roavvy Dev is first/default; prod is labelled "live data!");
  - `scripts/build_ios_release.sh` always adds `--flavor prod --dart-define=ROAVVY_ENV=prod` and refuses other flavors and envs;
  - `device_tests.yml` builds `--flavor prod` (scheme `prod`);
  - the README section "Running dev vs prod";
  - `tool/make_dev_icon.py` and `tool/add_ios_flavors.rb` (idempotent).

**Prod parity (evidence):** `flutter build ios --release --flavor prod --no-codesign --dart-define=ROAVVY_ENV=prod`, compared with the same build from `origin/main` (36a5cad3):
- `Info.plist`: identical, with the variables resolving to the old literal values.
- The app bundle's top-level files: identical.
- `GoogleService-Info.plist`: byte-identical (roavvy-prod / com.roavvy.prod).
- `xcodebuild -showBuildSettings` for bundle id, entitlements, team, icon, Info.plist file, product name, signing style, deployment target, Swift version, link flags and build mode: identical for `Debug/Release/Profile-prod` **and** for the untouched `Runner` `Debug/Release/Profile`.

### Dev setup supplied by M227 (done)

1. Register the apps in **roavvy-dev**: iOS `com.roavvy.dev`, Android `com.roavvy.dev` (and Web if wanted).
2. From `apps/mobile_flutter`:
   ```sh
   flutterfire configure --project=roavvy-dev \
     --ios-bundle-id=com.roavvy.dev --android-package-name=com.roavvy.dev \
     --platforms=ios,android,web \
     --out=lib/firebase/firebase_options_dev.dart
   ```
   This overwrites the placeholder; the class name stays the same.
3. Put the dev `GoogleService-Info.plist` in `ios/config/dev/`, and copy its `REVERSED_CLIENT_ID` into `ios/config/dev.xcconfig` (`GOOGLE_REVERSED_CLIENT_ID`).
4. Optionally put `google-services.json` in `android/app/src/dev/`.
5. **App Check:** register `com.roavvy.dev` (App Attest) in roavvy-dev and add a debug token for the simulator.
6. **Owner:** move the prod plist from `ios/Runner/` to `ios/config/prod/` in the main checkout. The build falls back with a warning until then.

**Simulator check (2026-11-30, iPhone 16 Pro, Debug-dev):**
- Roavvy Dev launches.
- Startup log: `env: dev (roavvy-dev)` → `firebase-and-notifications-ready` → `appcheck-activated` (App Check debug token issued) → `remote-config-initialised` → `database-opened-calling-runApp`.
- Remote Config network calls go to `firebaseremoteconfig.googleapis.com/v1/projects/roavvy-dev`, with no Firebase errors.
- The sign-in screen shows the orange DEV ribbon and Apple, Google, email and anonymous sign-in, with no Facebook button.
- Anonymous or Firestore sign-in was **not** exercised: there's no tap automation on the simulator.
