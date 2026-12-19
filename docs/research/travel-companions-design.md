# Travel companions: design note (M369 / M342)

Status: **for owner decision.** Nothing here is built. M369 shipped only the
client-side part: an "Invite friends" share (`InviteCard`, share card sheet)
and "Invite who you travelled with" on the trip memory sheet. Both send the
Trip card or a line of copy plus `https://www.roavvy.com`. There are no
accounts, no uploads, no referral codes and no `invite_shared` parameters
other than `source`.

This note covers what the next step, shared trips and a cooperative
"countries together" count, would need. It overlaps with M342 (travel
companions in Journey v2) and should go into one ADR.

## Options

| | Option | What the user gets | Backend | Privacy risk |
|---|---|---|---|---|
| A | **Share only** (shipped in M369) | Card + link; friend installs on their own | None | Lowest: the user picks what goes out |
| B | **Invite link with a token** | Friend opens the link, the app offers "You were on Japan, Mar 2025 with Alex?" and they accept | Firestore `invites/{token}` + Cloud Function to redeem; Universal Links | Medium: token reveals trip country and dates to anyone holding the link |
| C | **Mutual companions** | Accepted companions see a shared trip node and a "countries together" count | B plus a `companions` edge per pair and per-trip links; rules restricting reads to both parties | Higher: a persistent social graph; needs blocking, removal and deletion |
| D | **Contacts or nearby matching** | Auto-suggested companions | Contact hashing or location matching | Highest; not recommended |

Recommendation: stay on A until there's evidence people use it (watch
`invite_shared` by source). If it does well, build B and C together under
one ADR. Don't build D.

## Data model sketch (B + C)

```
invites/{token}                 // created by inviter, single use, 30-day TTL
  inviterUid, tripCountry, tripStart, tripEnd   // month precision only
  createdAt, expiresAt, redeemedBy?             // no photos, no coordinates

users/{uid}/companions/{otherUid}
  since, displayName? (opt-in), sharedTripIds[]

users/{uid}/tripLinks/{tripId}
  companionUid, countryCode, start, end         // derived, no photos
```

- Cloud Function `redeemInvite(token)` checks expiry and single use, then
  writes both `companions` edges and the trip links in one transaction.
- "Countries together" = the distinct `countryCode` values across
  `tripLinks` for that companion. Computed on the client from the user's own
  documents, so neither user ever reads the other's visit list.
- Rules: each user reads and writes only their own subtree. The Function
  writes the other side. `invites` can only be read through the Function.
- Hard rule 3 (Firestore holds derived metadata only) still holds: no photos
  or coordinates leave the device.

## Privacy questions for the owner

1. What does a companion see? Only the shared trip's country and month, or
   more of the inviter's map? (Proposal: only the shared trip.)
2. Display names: off by default, opt in per companion?
3. Removing a companion: does it delete both sides' trip links right away?
4. Account deletion: cascade to the other user's `companions` and
   `tripLinks` (add to the existing account-wipe path)?
5. Anonymous users: can they redeem invites, or does that require Sign in
   with Apple first? (Proposal: require sign-in, which helps against abuse.)
6. Abuse: rate-limit invite creation, make tokens single use, let users
   block. No free-text messages, so no moderation is needed.
7. Children and minimum age: does the social feature change the age rating?

## App Store privacy label impact

- **Option A (now):** no change. Nothing new is collected, and the analytics
  event is consent-gated with no PII.
- **Options B and C:** probably add "Other User Content" or "Contacts"
  (companion relationships), linked to the user, for App Functionality. If
  names are shown, "Name" also becomes linked. Review the label and the
  privacy policy (www.roavvy.com/privacy) before release.
- Universal Links for invite tokens need an `apple-app-site-association`
  entry on roavvy.com, a web_marketing deploy.

## Still not planned

Leaderboards, friend lists, public profiles, contact upload. Cooperative
features only (ADR-199).
