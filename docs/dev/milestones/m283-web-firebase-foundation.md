# M283: Firebase on the website, and the `/me` shell

Part of [M283–M292](m283-m292-plan.md). ADR-191. Area: `apps/web_marketing`,
Firebase console config.

## Goal
The website can talk to Firebase Auth and Firestore on a private `/me`
section, without slowing down or changing the public marketing pages.

## Scope
- **SDK.** Add `firebase` (v12, modular). Import it only from `/me` code, as a
  dynamic import, so it lands in its own chunk. Marketing pages must not load
  it (checked by a bundle test).
- **Config.**
  - `src/firebase/config.ts` reads `VITE_FIREBASE_ENV=dev|prod`, plus the web
    app config for roavvy-dev and roavvy-prod. These are the web apps already
    registered in `firebase_options_{dev,prod}.dart`. They are public config,
    not secrets.
  - Prod is the default only for `npm run build:prod`.
  - `npm run dev` uses dev.
- **Routes.**
  - `/me`, `/me/sign-in`, `/me/global`, `/me/countries`, `/me/trips`,
    `/me/achievements`.
  - These render inside a `MeLayout` with tabs and an account menu.
  - Not prerendered with content: one shell page, `me.html`, prerendered with
    `noindex` and a loading state.
- **Hosting.**
  - Add a rewrite `/me/**` → `/me.html` to `apps/web_marketing/firebase.json`.
  - `/me` itself is served by `cleanUrls`.
  - Leave the other routes unchanged.
- **Headers on `/me`.**
  - `X-Robots-Tag: noindex`.
  - `Cache-Control: no-store` on `me.html`.
  - A Content-Security-Policy that allows only:
    - self;
    - `*.googleapis.com`, `*.firebaseapp.com`, `apis.google.com` and
      `appleid.cdn-apple.com`, as auth needs them;
    - `firestore.googleapis.com`.
- **Auth domains.** Add `roavvy.com` and `www.roavvy.com` to the Authorized
  domains in roavvy-prod. In roavvy-dev, add the dev preview channel domain.
- **App Check.**
  - Check whether Firestore enforcement is on for prod.
  - If it is, register the web app with reCAPTCHA Enterprise and initialise
    App Check in `/me`.
  - If it isn't, register it in monitor mode.
- **Deploy safety.**
  - Document, in the web_marketing README, that a Hosting deploy runs only
    from `apps/web_marketing`.
  - Add a guard so a root-level `firebase deploy --only hosting` can't
    overwrite the site: rename or remove the stale root Hosting block (Flutter
    web, M112), or add a hosting target. The owner decides which; the default
    is to remove the root block, because Flutter web isn't served.
- **Dev deploy.** `npm run deploy:dev` deploys to a roavvy-dev preview
  channel, so the production site is never used for testing.

## Acceptance
- Marketing pages: same HTML as before, no Firebase requests (checked in
  DevTools), Lighthouse score unchanged.
- `/me` on a dev preview channel loads, shows "Sign in", and isn't indexable.
- A root-level Hosting deploy can no longer replace the marketing site.

## Out of scope
Sign-in UI (M284) and stats (M285+).
