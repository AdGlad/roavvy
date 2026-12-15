# M284: Sign in on the website

Part of [M283–M292](m283-m292-plan.md). ADR-191. Area: `apps/web_marketing`
(`src/me/auth/`).

## Goal
A Roavvy user signs in on the web with the same login as the app and lands
on their dashboard. Nobody ends up with a confusing new empty account.

## Design
- **Providers:**
  - **Apple:** `OAuthProvider('apple.com')`, using the Services ID
    `com.roavvy.prod`. Add the Firebase auth handler
    (`roavvy-prod.firebaseapp.com/__/auth/handler`) to the Services ID return
    URLs, which is an owner step in the Apple Developer portal.
  - **Google:** `GoogleAuthProvider`.
  - **Email and password:** sign-in only, with "Forgot password?"
    (`sendPasswordResetEmail`).
  - **Facebook:** later (plan decision 4).
- **Popup or redirect.**
  - Use `signInWithPopup` on desktop, and `signInWithRedirect` on mobile
    Safari and in-app browsers, where popups are blocked.
  - Handle `getRedirectResult` on load.
- **Persistence:** `browserLocalPersistence`, so the user stays signed in on
  that browser. Sign out (account menu) calls `signOut` and returns to `/`.
- **Nav:** a small auth-state hook drives the marketing nav: **Sign in**, or
  **My Roavvy** with an initial. It loads Firebase lazily, and only after
  idle, so it doesn't slow the first paint.
- **Empty-account guard.**
  - After a sign-in, if `metadata.creationTime` is within the last 60 s **and**
    the user has no data (all five collections empty), the web created an
    account by mistake.
  - Show "We couldn't find Roavvy data for this login. In the app, check
    Settings → Account to see which sign-in you used." Then call
    `user.delete()` and sign out.
  - Existing accounts with no data yet (old enough) get the normal "no data
    yet" empty state instead.
- **Anonymous app users.**
  - The help panel "Used Roavvy without an account?" explains it in 3 steps:
    open the app → Settings → Sign in with Apple or Google, which links the
    existing data; then come back here.
  - Check that the app's link flow keeps the uid (`linkWithCredential`). The
    report says it does, falling back to `signInWithCredential`.
  - The fallback, when the Apple ID is already used by another account,
    switches uid. The help text should say "use the sign-in you chose in the
    app".
- **Errors:** friendly text for `popup-closed-by-user`,
  `account-exists-with-different-credential` ("You used another sign-in
  method with this email"), `wrong-password`, `too-many-requests` and network
  errors.
- **Route guard:** `/me/*` without a user redirects to `/me/sign-in?next=…`.

## Acceptance (dev preview channel)
- Apple, Google and email sign-in work on desktop Chrome, desktop Safari and
  iPhone Safari.
- A test login with no Roavvy account sees the explanation, and the account
  is deleted. Check in the Auth console that nothing is left.
- Sign out clears the session, and reloading `/me` asks to sign in again.

## Owner steps
- Add the return URL to the Apple Services ID.
- Confirm the Google OAuth consent screen shows "Roavvy" (it's already used by
  the app).
