import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/country_names.dart';
import '../../core/providers.dart';
import '../../photo_scan_channel.dart';
import '../travel_timeline/country_scene_icons.dart' show flagEmoji;
import 'onboarding_profile.dart';

// M357 / ADR-199: onboarding after the Welcome screen (`ux_v3_first_run`).
//
//   1. "Where's home?"  — country picker, suggestion from the device locale.
//   2. "How many countries do you think you've been to?" — slider 0–60.
//   3. Photo explainer → "Find my trips" asks iOS for photo access.
//
// Steps 1 and 2 are skippable. The happy path is three taps from Welcome to
// the iOS prompt: Continue (home pre-filled from the locale), Continue (the
// guess), Find my trips. Art is vector only (icons, shapes and the bundled
// flag SVGs); the old stock photos are no longer used here.

const _kTeal = Color(0xFF0F6E66);

/// Asks iOS for photo access. Tests override it.
final onboardingPhotoPermissionProvider =
    Provider<Future<PhotoPermissionStatus> Function()>(
      (ref) => requestPhotoPermission,
    );

/// The three-step v3 onboarding. Calls [onComplete] after onboarding is
/// marked complete; `goToScan` is true after "Find my trips".
class OnboardingV3Flow extends ConsumerStatefulWidget {
  const OnboardingV3Flow({super.key, required this.onComplete});

  final Future<void> Function({bool goToScan}) onComplete;

  @override
  ConsumerState<OnboardingV3Flow> createState() => _OnboardingV3FlowState();
}

class _OnboardingV3FlowState extends ConsumerState<OnboardingV3Flow> {
  static const _steps = 3;
  static const _defaultGuess = 10;

  int _step = 0;
  bool _busy = false;
  String? _home;
  bool _homeTouched = false;
  int _guess = _defaultGuess;

  String? get _homeOrSuggestion =>
      _homeTouched ? _home : ref.read(deviceRegionProvider);

  OnboardingProfileStore get _store => ref.read(onboardingProfileStoreProvider);

  Future<void> _saveSafely(Future<void> Function() write) async {
    try {
      await write();
    } catch (e) {
      debugPrint('[onboarding] profile save failed: $e');
    }
    ref.invalidate(onboardingProfileProvider);
  }

  void _go(int step) => setState(() => _step = step);

  Future<void> _homeContinue() async {
    final home = _homeOrSuggestion;
    await _saveSafely(() => _store.saveHomeCountry(home));
    if (mounted) _go(1);
  }

  Future<void> _homeSkip() async {
    await _saveSafely(() => _store.saveHomeCountry(null));
    if (mounted) _go(1);
  }

  Future<void> _guessContinue() async {
    await _saveSafely(() => _store.saveFirstGuess(_guess));
    if (mounted) _go(2);
  }

  Future<void> _guessSkip() async {
    await _saveSafely(() => _store.saveFirstGuess(null));
    if (mounted) _go(2);
  }

  Future<void> _findMyTrips() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      try {
        await ref.read(onboardingPhotoPermissionProvider)();
      } catch (e) {
        // The scan asks again and reports a denial itself.
        debugPrint('[onboarding] photo permission failed: $e');
      }
      await _finish(goToScan: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _notNow() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _finish(goToScan: false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _finish({required bool goToScan}) async {
    await ref.read(roavvyDatabaseProvider).markOnboardingComplete();
    await widget.onComplete(goToScan: goToScan);
  }

  @override
  Widget build(BuildContext context) {
    final step = switch (_step) {
      0 => _HomeStep(
        key: const ValueKey('onboarding-step-home'),
        selected: _homeOrSuggestion,
        suggestion: ref.watch(deviceRegionProvider),
        onSelect:
            (code) => setState(() {
              _homeTouched = true;
              _home = code;
            }),
      ),
      1 => _GuessStep(
        key: const ValueKey('onboarding-step-guess'),
        guess: _guess,
        onChanged: (v) => setState(() => _guess = v),
      ),
      _ => const _PhotoStep(key: ValueKey('onboarding-step-photos')),
    };
    final (
      String primary,
      VoidCallback? onPrimary,
      String secondary,
      VoidCallback? onSecondary,
    ) = switch (_step) {
      0 => (
        'Continue',
        _homeOrSuggestion == null ? null : _homeContinue,
        'Skip',
        _homeSkip,
      ),
      1 => ('Continue', _guessContinue, 'Skip', _guessSkip),
      _ => (
        'Find my trips',
        _busy ? null : _findMyTrips,
        'Not now',
        _busy ? null : _notNow,
      ),
    };
    return Scaffold(
      key: const Key('onboarding-v3'),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 48,
                child: Row(
                  children: [
                    if (_step > 0)
                      IconButton(
                        key: const Key('onboarding-back'),
                        tooltip: 'Back',
                        icon: const Icon(Icons.arrow_back),
                        onPressed: _busy ? null : () => _go(_step - 1),
                      )
                    else
                      const SizedBox(width: 48),
                    Expanded(child: _ProgressDots(step: _step, count: _steps)),
                    const SizedBox(width: 48),
                  ],
                ),
              ),
              Expanded(child: step),
              const SizedBox(height: 12),
              FilledButton(
                key: const Key('onboarding-primary'),
                style: FilledButton.styleFrom(
                  backgroundColor: _kTeal,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(54),
                  textStyle: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onPressed: onPrimary,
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
                        : Text(primary),
              ),
              const SizedBox(height: 4),
              TextButton(
                key: const Key('onboarding-secondary'),
                style: TextButton.styleFrom(
                  foregroundColor: _kTeal,
                  minimumSize: const Size.fromHeight(44),
                ),
                onPressed: onSecondary,
                child: Text(secondary),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Shared pieces ──────────────────────────────────────────────────────────

class _ProgressDots extends StatelessWidget {
  const _ProgressDots({required this.step, required this.count});

  final int step;
  final int count;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      key: const Key('onboarding-progress'),
      label: 'Step ${step + 1} of $count',
      child: ExcludeSemantics(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(count, (i) {
            final active = i == step;
            return AnimatedContainer(
              duration:
                  MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 200),
              margin: const EdgeInsets.symmetric(horizontal: 4),
              width: active ? 22 : 8,
              height: 8,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                color: i <= step ? _kTeal : cs.outlineVariant,
              ),
            );
          }),
        ),
      ),
    );
  }
}

/// A round vector badge used as each step's art.
class _StepArt extends StatelessWidget {
  const _StepArt({required this.icon, this.child, this.size = 96});

  final IconData icon;
  final Widget? child;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Center(
        child: Container(
          width: size,
          height: size,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF0F9D8A), _kTeal],
            ),
          ),
          clipBehavior: Clip.antiAlias,
          alignment: Alignment.center,
          child: child ?? Icon(icon, size: size * 0.5, color: Colors.white),
        ),
      ),
    );
  }
}

class _StepHeader extends StatelessWidget {
  const _StepHeader({required this.title, this.body});

  final String title;
  final String? body;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        if (body != null) ...[
          const SizedBox(height: 8),
          Text(
            body!,
            textAlign: TextAlign.center,
            style: text.bodyLarge?.copyWith(color: cs.onSurfaceVariant),
          ),
        ],
      ],
    );
  }
}

/// A country's flag the way the app draws flags elsewhere: the bundled SVG,
/// with the emoji while it loads.
class _Flag extends StatelessWidget {
  const _Flag(this.code, {this.width = 32, this.height = 22});

  final String code;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: SvgPicture.asset(
        'assets/flags/svg/${code.toLowerCase()}.svg',
        width: width,
        height: height,
        fit: BoxFit.cover,
        placeholderBuilder:
            (_) => SizedBox(
              width: width,
              height: height,
              child: Center(child: Text(flagEmoji(code))),
            ),
      ),
    );
  }
}

String _countryName(String code) => kCountryNames[code] ?? code;

// ── Step 1: Where's home? ──────────────────────────────────────────────────

class _HomeStep extends StatefulWidget {
  const _HomeStep({
    super.key,
    required this.selected,
    required this.suggestion,
    required this.onSelect,
  });

  final String? selected;
  final String? suggestion;
  final ValueChanged<String> onSelect;

  @override
  State<_HomeStep> createState() => _HomeStepState();
}

class _HomeStepState extends State<_HomeStep> {
  final _search = TextEditingController();
  String _query = '';

  static final List<MapEntry<String, String>> _all =
      kCountryNames.entries.toList()
        ..sort((a, b) => a.value.compareTo(b.value));

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<MapEntry<String, String>> get _matches {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _all;
    return _all
        .where(
          (e) => e.value.toLowerCase().contains(q) || e.key.toLowerCase() == q,
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final suggestion = widget.suggestion;
    final matches = _matches;
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        _StepArt(
          icon: Icons.home_rounded,
          size: 80,
          child:
              selected == null ? null : _Flag(selected, width: 80, height: 80),
        ),
        const SizedBox(height: 16),
        const _StepHeader(
          title: 'Where’s home?',
          body: 'We use it for distances and your travel records.',
        ),
        const SizedBox(height: 12),
        if (selected != null)
          Semantics(
            liveRegion: true,
            child: Text(
              'Home: ${_countryName(selected)}',
              key: const Key('onboarding-home-selected'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: _kTeal,
              ),
            ),
          ),
        const SizedBox(height: 8),
        TextField(
          key: const Key('onboarding-home-search'),
          controller: _search,
          onChanged: (v) => setState(() => _query = v),
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: 'Search countries',
            isDense: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: ListView(
            key: const Key('onboarding-home-list'),
            children: [
              if (suggestion != null && _query.trim().isEmpty)
                _CountryTile(
                  code: suggestion,
                  subtitle: 'Suggested from your phone’s region',
                  selected: selected == suggestion,
                  onTap: () => widget.onSelect(suggestion),
                ),
              for (final e in matches)
                if (!(suggestion == e.key && _query.trim().isEmpty))
                  _CountryTile(
                    code: e.key,
                    selected: selected == e.key,
                    onTap: () => widget.onSelect(e.key),
                  ),
              if (matches.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'No country matches “${_query.trim()}”.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: cs.onSurfaceVariant),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CountryTile extends StatelessWidget {
  const _CountryTile({
    required this.code,
    required this.selected,
    required this.onTap,
    this.subtitle,
  });

  final String code;
  final bool selected;
  final VoidCallback onTap;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: ListTile(
        key: Key('onboarding-home-$code'),
        contentPadding: const EdgeInsets.symmetric(horizontal: 8),
        leading: ExcludeSemantics(child: _Flag(code)),
        title: Text(_countryName(code)),
        subtitle: subtitle == null ? null : Text(subtitle!),
        trailing:
            selected ? const Icon(Icons.check_circle, color: _kTeal) : null,
        onTap: onTap,
      ),
    );
  }
}

// ── Step 2: the guess ──────────────────────────────────────────────────────

class _GuessStep extends StatelessWidget {
  const _GuessStep({super.key, required this.guess, required this.onChanged});

  final int guess;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          const _StepArt(icon: Icons.public),
          const SizedBox(height: 20),
          const _StepHeader(
            title: 'How many countries do you think you’ve been to?',
            body: 'Take a guess. We’ll see how close you are.',
          ),
          const SizedBox(height: 28),
          ExcludeSemantics(
            child: Text(
              guessNumber(guess),
              key: const Key('onboarding-guess-number'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'ArchivoBlack',
                fontSize: 56,
                color: _kTeal,
                height: 1.1,
              ),
            ),
          ),
          const SizedBox(height: 4),
          ExcludeSemantics(
            child: Text(
              guessLabel(guess),
              key: const Key('onboarding-guess-label'),
              textAlign: TextAlign.center,
              style: text.titleMedium?.copyWith(
                color: cs.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Semantics(
            label: 'Countries you think you’ve been to',
            value: '${guessNumber(guess)}, ${guessLabel(guess)}',
            child: Slider(
              key: const Key('onboarding-guess-slider'),
              value: guess.toDouble(),
              min: 0,
              max: kMaxCountryGuess.toDouble(),
              divisions: kMaxCountryGuess,
              activeColor: _kTeal,
              onChanged: (v) => onChanged(v.round()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: ExcludeSemantics(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('0', style: text.bodySmall),
                  Text('$kMaxCountryGuess+', style: text.bodySmall),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Step 3: photo explainer ────────────────────────────────────────────────

class _PhotoStep extends StatelessWidget {
  const _PhotoStep({super.key});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: const [
          SizedBox(height: 8),
          _StepArt(icon: Icons.photo_library_rounded),
          SizedBox(height: 20),
          _StepHeader(
            title: 'Let’s find your trips',
            body:
                'Next, your phone asks for photo access. Choose “Allow Full '
                'Access” so Roavvy can find every trip.',
          ),
          SizedBox(height: 24),
          _Point(
            icon: Icons.place_outlined,
            text: 'We read where and when your photos were taken.',
          ),
          _Point(
            icon: Icons.lock_outline,
            text: 'Your photos never leave your phone.',
          ),
          _Point(
            icon: Icons.timer_outlined,
            text: 'Most libraries take a minute or two.',
          ),
        ],
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: _kTeal.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: ExcludeSemantics(child: Icon(icon, color: _kTeal)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodyLarge),
          ),
        ],
      ),
    );
  }
}
