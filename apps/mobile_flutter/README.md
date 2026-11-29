# mobile_flutter — Roavvy

The Roavvy iOS-first Flutter app. See `CLAUDE.md` for the stack and rules.

## Running dev vs prod (ADR-187, M228)

There are two apps, installable side by side:

| Flavor | App | Bundle / application id | Firebase project |
|---|---|---|---|
| `dev` | **Roavvy Dev** (orange DEV icon + ribbon) | `com.roavvy.dev` | `roavvy-dev` |
| `prod` | **Roavvy** (the live App Store app) | `com.roavvy.prod` | `roavvy-prod` |

**Day-to-day development uses dev:**

```sh
scripts/run-dev.sh                       # from the repo root
# or
flutter run --flavor dev --dart-define=ROAVVY_ENV=dev
```

VS Code: pick **Roavvy Dev (roavvy-dev)** in Run and Debug (`.vscode/launch.json`).

**Prod is explicit** (it talks to live user data):

```sh
flutter run --flavor prod --dart-define=ROAVVY_ENV=prod
scripts/build_ios_release.sh             # App Store build — always prod
```

Rules enforced at startup (`lib/core/env/app_env.dart`):

- `--flavor` and `ROAVVY_ENV` must agree, or the app refuses to start.
- A release build with neither is refused.
- The Xcode `Runner` scheme (and a plain `flutter run` without `--flavor`) is
  still the **prod** app, exactly as before M228 — so an Xcode archive of
  `Runner` keeps producing the live app.

Settings → Privacy & account → **About** shows the environment and project in
dev builds and in debug prod builds.

### Firebase config files (git-ignored)

| File | Where to get it |
|---|---|
| `ios/config/prod/GoogleService-Info.plist` | Firebase console → roavvy-prod → Your apps → Roavvy (iOS). Moved from `ios/Runner/` (the build still falls back there with a warning). |
| `ios/config/dev/GoogleService-Info.plist` | roavvy-dev → Roavvy Dev (iOS), app `1:418872422426:ios:c9182265c3d600ac24a1a3` |

`lib/firebase/firebase_options_{dev,prod}.dart` are committed (public client
keys only). Facebook login is configured on prod only, so Roavvy Dev hides the
Facebook button.

### Regenerating

- Dev icon: `python3 tool/make_dev_icon.py` (never modifies `AppIcon`).
- iOS flavors were added by `tool/add_ios_flavors.rb` (one-off, idempotent).
