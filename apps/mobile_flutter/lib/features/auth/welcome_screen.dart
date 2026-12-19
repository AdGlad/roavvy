import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/providers.dart';
import '../legal/terms_screen.dart';
import '../legal/terms_service.dart';

// M356 / ADR-199: the first screen of a fresh install with
// `ux_v3_first_run` on. "Start exploring" starts an anonymous account (no
// sign-in screen); "I already have an account" opens the existing sign-in.
// The Terms are accepted here with one checkbox line (the same clickwrap as
// the Terms screen's checkbox), so a new user never sees the separate gate.

const _kTeal = Color(0xFF0F6E66);
const _kPrivacyUrl = 'https://www.roavvy.com/privacy';

/// Starts an anonymous Firebase account. Tests override it.
final anonymousSignInProvider = Provider<Future<void> Function()>(
  (ref) => () async {
    await FirebaseAuth.instance.signInAnonymously();
  },
);

/// Records Terms acceptance. Tests override it.
final acceptTermsProvider = Provider<Future<void> Function()>(
  (ref) => TermsService.acceptCurrent,
);

class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  bool? _agreed;
  bool _busy = false;
  String? _error;

  /// The checkbox: the user's tick, else ticked when the current Terms were
  /// already accepted (e.g. a returning user after sign-out).
  bool get _isAgreed =>
      _agreed ?? (ref.read(termsAcceptedProvider).valueOrNull ?? false);

  Future<void> _start() async {
    if (_busy || !_isAgreed) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(acceptTermsProvider)();
      ref.invalidate(termsAcceptedProvider);
      await ref.read(anonymousSignInProvider)();
      // The router moves on to the app when auth state changes.
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _error =
                  'We couldn’t get started. Check your connection and '
                  'try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openTerms() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const TermsScreen()));
  }

  void _openPrivacy() {
    launchUrl(Uri.parse(_kPrivacyUrl), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(termsAcceptedProvider);
    final agreed = _isAgreed;
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      key: const Key('welcome-screen'),
      body: SafeArea(
        child: LayoutBuilder(
          builder:
              (context, constraints) => SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 32),
                      ExcludeSemantics(
                        child: Center(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: Image.asset(
                              'assets/onboarding/tokyo.jpg',
                              width: 220,
                              height: 220,
                              fit: BoxFit.cover,
                              errorBuilder:
                                  (context, error, stack) =>
                                      const SizedBox(width: 220, height: 220),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 32),
                      Text(
                        'Discover everywhere you’ve been',
                        textAlign: TextAlign.center,
                        style: text.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Roavvy finds the countries in your photos and puts '
                        'them on your map. Your photos never leave your phone.',
                        textAlign: TextAlign.center,
                        style: text.bodyLarge?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 40),
                      if (_error != null) ...[
                        Text(
                          _error!,
                          key: const Key('welcome-error'),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: cs.error),
                        ),
                        const SizedBox(height: 12),
                      ],
                      FilledButton(
                        key: const Key('welcome-start'),
                        style: FilledButton.styleFrom(
                          backgroundColor: _kTeal,
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(54),
                          textStyle: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        onPressed: agreed && !_busy ? _start : null,
                        child:
                            _busy
                                ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                                : const Text('Start exploring'),
                      ),
                      const SizedBox(height: 8),
                      _TermsLine(
                        agreed: agreed,
                        onChanged:
                            (v) => setState(() {
                              _agreed = v ?? false;
                              _error = null;
                            }),
                        onTerms: _openTerms,
                        onPrivacy: _openPrivacy,
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        key: const Key('welcome-have-account'),
                        style: TextButton.styleFrom(foregroundColor: _kTeal),
                        onPressed: _busy ? null : () => context.go('/login'),
                        child: const Text('I already have an account'),
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
        ),
      ),
    );
  }
}

/// "By continuing you agree to the Terms and Privacy Policy", with a
/// checkbox and both documents as links.
class _TermsLine extends StatelessWidget {
  const _TermsLine({
    required this.agreed,
    required this.onChanged,
    required this.onTerms,
    required this.onPrivacy,
  });

  final bool agreed;
  final ValueChanged<bool?> onChanged;
  final VoidCallback onTerms;
  final VoidCallback onPrivacy;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    final link = style?.copyWith(
      color: _kTeal,
      fontWeight: FontWeight.w600,
      decoration: TextDecoration.underline,
    );
    Widget linkText(String label, VoidCallback onTap, Key key) => InkWell(
      key: key,
      onTap: onTap,
      child: Text(label, style: link),
    );
    return Row(
      children: [
        Checkbox(
          key: const Key('welcome-terms-checkbox'),
          value: agreed,
          activeColor: _kTeal,
          onChanged: onChanged,
        ),
        Expanded(
          child: Text.rich(
            TextSpan(
              style: style,
              children: [
                const TextSpan(text: 'By continuing you agree to the '),
                WidgetSpan(
                  alignment: PlaceholderAlignment.baseline,
                  baseline: TextBaseline.alphabetic,
                  child: linkText(
                    'Terms',
                    onTerms,
                    const Key('welcome-terms-link'),
                  ),
                ),
                const TextSpan(text: ' and '),
                WidgetSpan(
                  alignment: PlaceholderAlignment.baseline,
                  baseline: TextBaseline.alphabetic,
                  child: linkText(
                    'Privacy Policy',
                    onPrivacy,
                    const Key('welcome-privacy-link'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
