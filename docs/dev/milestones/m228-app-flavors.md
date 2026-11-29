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
