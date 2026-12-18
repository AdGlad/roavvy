/// Where GoRouter should send the user for [path], or null to stay.
///
/// With [firstRunV3] (`ux_v3_first_run`, M356) a signed-out user on native
/// lands on the Welcome screen ('/welcome'), which starts an anonymous
/// account; '/login' stays reachable from it ("I already have an account").
/// With the flag off this is exactly the pre-M356 behaviour: the app route
/// is gated to '/login'.
String? resolveAuthRedirect({
  required String path,
  required bool isLoading,
  required bool isLoggedIn,
  required bool firstRunV3,
  required bool isWeb,
}) {
  // Native never shows the web marketing landing page ('/').
  if (!isWeb && path == '/') return '/app';
  if (isLoading) return null;

  final welcomeOn = firstRunV3 && !isWeb;
  if (isLoggedIn) {
    if (path == '/' || path == '/login' || path == '/welcome') return '/app';
    return null;
  }
  if (path.startsWith('/app')) return welcomeOn ? '/welcome' : '/login';
  if (path == '/welcome' && !welcomeOn) return '/login';
  return null;
}
