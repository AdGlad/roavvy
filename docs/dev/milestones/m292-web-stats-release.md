# M292: Release "My Roavvy" on roavvy.com

Part of [M283–M292](m283-m292-plan.md). ADR-191.

## Steps
1. **Dev end-to-end** on the roavvy-dev preview channel, using the dev test
   account (20 countries) and a fresh email account:
   - sign in with each provider;
   - the empty-account guard;
   - every page;
   - phone and desktop;
   - dark mode;
   - sign out.
2. **Parity:** the owner's prod numbers in a local prod build match the app.
   Run read-only, with the owner signed in.
3. **Security review:**
   - rules unchanged for the five collections;
   - no writes from the web (M290's summary is written by the app only);
   - CSP;
   - the noindex headers;
   - no tokens in the bundle except the public Firebase config;
   - App Check status.
4. **Privacy:**
   - Update the Privacy Policy page: the website reads your Roavvy travel
     data only when you sign in. Nothing is stored or shared.
   - Note the M291 aggregates if they ship.
5. **Owner steps:**
   - the Apple Services ID return URL;
   - the Authorized domains;
   - App Check registration, if enforced.
6. **Prod deploy** from `apps/web_marketing` with `--project roavvy-prod`,
   after owner approval.
7. **Turn it on:** the **Sign in** nav link and a "See your stats on the web"
   line on Features. Optional: an app Settings link "View my stats on the
   web".
8. **FAQ / Support copy:** "Why don't I see my regions?" (update the app,
   M290) and "I used the app without an account" (link steps).

## Rollback
Remove the nav link and redeploy. `/me` can stay deployed but unlinked;
nothing writes data.
