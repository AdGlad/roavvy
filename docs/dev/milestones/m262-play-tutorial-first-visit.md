# M262: How to Play waits until the Play tab is opened

Owner report (2026-12-09): "At sign-up you get the Scan now page while the How
to Play animation is running. You do not need to show How to Play until the
user navigates to the page for the first time."

## Cause

`MainShell` keeps every tab mounted in an `IndexedStack`, so
`WorldLeapLobbyScreen` is built at launch, including straight after sign-up.
Its `initState` scheduled the tutorial on the first frame, so the How to Play
dialog opened on top of the Map tab's "Scan now" page, and was marked seen
before the player had ever opened Play.

## Fix

`world_leap_lobby_screen.dart` listens to `TickerMode.getNotifier(context)`.
The shell already wraps each tab in `TickerMode(enabled: tab == selected)`.
The tutorial is checked only once that turns true, which happens the first
time the Play tab is shown. If the player leaves the tab before the dialog
opens, the check runs again on the next visit. The "seen" flag is unchanged.

No change to the shell or the tutorial itself.

## Tests

`test/features/world_leap/world_leap_tutorial_test.dart`, group "M262":
- mounted but hidden (as in the shell): no dialog, not marked seen;
- the first time the tab is shown: the dialog opens and is marked seen;
- a later visit: not shown again.

The hidden-tab test fails on the old code.
