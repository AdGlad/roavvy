import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/country_names.dart';
import '../../merch/shopify_pricing_repository.dart'
    show shopifyPricingProvider;
import 'signature_tee_widgets.dart';
import 'signature_tees.dart' show groupTitle;
import 'wear_it.dart';

/// What the traveller did with the sheet.
///
/// [open] is the tee to open (a [WearItSingle] or [WearItPair]; a
/// [WearItMany] resolves to the country picked). [notNow] is the "Not now"
/// button, which mutes the sheet. Both unset: dismissed by a drag or a tap
/// outside.
typedef WearItResult = ({WearItOffer? open, bool notNow});

const WearItResult _dismissed = (open: null, notNow: false);

/// Shows the "Wear it" sheet for [offer] and returns what the traveller did
/// (dismissed if the sheet is closed any other way).
Future<WearItResult> showWearItSheet(
  BuildContext context,
  WearItOffer offer,
) async {
  final result = await showModalBottomSheet<WearItResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.55),
    builder: (_) => WearItSheet(offer: offer),
  );
  return result ?? _dismissed;
}

String _flag(String code) {
  if (code.length != 2) return '';
  const base = 0x1F1E6 - 0x41;
  final c = code.toUpperCase();
  return String.fromCharCode(base + c.codeUnitAt(0)) +
      String.fromCharCode(base + c.codeUnitAt(1));
}

String _name(String code) => kCountryNames[code.toUpperCase()] ?? code;

const Color _sunset = Color(0xFFFF6F00);
const Color _gold = Color(0xFFF2C94C);

/// The sheet: the new country's design on the shirt, big, with
/// **Make my tee** and **Not now**. Several new countries get a row of
/// flags to pick from; the shirt follows the pick.
class WearItSheet extends ConsumerStatefulWidget {
  const WearItSheet({super.key, required this.offer});

  final WearItOffer offer;

  @override
  ConsumerState<WearItSheet> createState() => _WearItSheetState();
}

class _WearItSheetState extends ConsumerState<WearItSheet> {
  late String _picked = switch (widget.offer) {
    WearItSingle(:final countryCode) => countryCode,
    WearItPair(:final pair) => pair.a,
    WearItMany(:final countryCodes) => countryCodes.first,
  };

  /// The tee "Make my tee" opens.
  WearItOffer get _choice => switch (widget.offer) {
    WearItMany() => WearItSingle(_picked),
    final other => other,
  };

  String get _headline => switch (widget.offer) {
    WearItPair(:final pair) => 'Wear ${groupTitle(pair.codes)}',
    _ => 'Wear ${_name(_picked)}',
  };

  String get _eyebrow => switch (widget.offer) {
    WearItSingle() => 'NEW COUNTRY',
    WearItPair() => 'TWO NEW COUNTRIES',
    WearItMany(:final countryCodes) => '${countryCodes.length} NEW COUNTRIES',
  };

  String get _subtitle => switch (widget.offer) {
    WearItSingle() => 'Roavvy: your newest memory, ready to wear',
    WearItPair() => 'Roavvy: both of them, on one shirt',
    WearItMany() => 'Roavvy: pick the one to wear first',
  };

  @override
  Widget build(BuildContext context) {
    final price =
        ref.watch(shopifyPricingProvider).valueOrNull?.tshirtFromPrice;
    final offer = widget.offer;
    final media = MediaQuery.of(context);
    // The shirt takes what the screen can spare, never so much that the
    // buttons leave it.
    final shirtHeight = (media.size.height * 0.42).clamp(220.0, 420.0);

    return Container(
      key: const Key('wear-it-sheet'),
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFF4E5), Colors.white],
          stops: [0, 0.6],
        ),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                _eyebrow,
                style: const TextStyle(
                  fontSize: 12,
                  letterSpacing: 1.6,
                  fontWeight: FontWeight.w800,
                  color: _sunset,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _headline,
                key: const Key('wear-it-headline'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 26,
                  height: 1.15,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1C1C1E),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                price == null ? _subtitle : '$_subtitle · from $price',
                key: const Key('wear-it-subtitle'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.black.withValues(alpha: 0.6),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: shirtHeight,
                child: _Reveal(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 280),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    child: _Shirt(
                      key: ValueKey(_choice.countries.join('-')),
                      offer: _choice,
                    ),
                  ),
                ),
              ),
              if (offer is WearItMany) ...[
                const SizedBox(height: 12),
                _CountryPicker(
                  codes: offer.countryCodes,
                  picked: _picked,
                  onPick: (c) => setState(() => _picked = c),
                ),
              ],
              const SizedBox(height: 18),
              _MakeButton(
                onPressed:
                    () => Navigator.of(
                      context,
                    ).pop<WearItResult>((open: _choice, notNow: false)),
              ),
              const SizedBox(height: 4),
              TextButton(
                key: const Key('wear-it-not-now'),
                onPressed:
                    () => Navigator.of(
                      context,
                    ).pop<WearItResult>((open: null, notNow: true)),
                style: TextButton.styleFrom(
                  foregroundColor: Colors.black.withValues(alpha: 0.55),
                ),
                child: const Text('Not now'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The design on the shirt, on a warm glow.
class _Shirt extends StatelessWidget {
  const _Shirt({super.key, required this.offer});

  final WearItOffer offer;

  @override
  Widget build(BuildContext context) {
    final art = switch (offer) {
      WearItPair(:final pair) => SignatureTeeArt(
        countryCode: pair.a,
        groupWith: pair.rest,
      ),
      WearItSingle(:final countryCode) => SignatureTeeArt(
        countryCode: countryCode,
      ),
      WearItMany(:final countryCodes) => SignatureTeeArt(
        countryCode: countryCodes.first,
      ),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: RadialGradient(
          colors: [_gold.withValues(alpha: 0.45), _gold.withValues(alpha: 0.0)],
          radius: 0.75,
        ),
      ),
      child: Center(child: AspectRatio(aspectRatio: 0.86, child: art)),
    );
  }
}

/// Scales and fades the shirt in once, as the sheet arrives.
class _Reveal extends StatelessWidget {
  const _Reveal({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 520),
    curve: Curves.easeOutCubic,
    builder:
        (context, t, child) => Opacity(
          opacity: t,
          child: Transform.scale(scale: 0.9 + 0.1 * t, child: child),
        ),
    child: child,
  );
}

/// The new countries as chips, wrapping; the picked one is highlighted.
class _CountryPicker extends StatelessWidget {
  const _CountryPicker({
    required this.codes,
    required this.picked,
    required this.onPick,
  });

  final List<String> codes;
  final String picked;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final c in codes)
        ChoiceChip(
          key: Key('wear-it-pick-$c'),
          selected: c == picked,
          showCheckmark: false,
          onSelected: (_) => onPick(c),
          label: Text('${_flag(c)}  ${_name(c)}'),
          selectedColor: _gold.withValues(alpha: 0.55),
          backgroundColor: Colors.white,
          side: BorderSide(
            color: c == picked ? _sunset : Colors.black.withValues(alpha: 0.12),
          ),
          labelStyle: TextStyle(
            fontWeight: c == picked ? FontWeight.w700 : FontWeight.w500,
            color: const Color(0xFF1C1C1E),
          ),
        ),
    ],
  );
}

/// The primary button: warm gradient, rounded, a little glow.
class _MakeButton extends StatelessWidget {
  const _MakeButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      gradient: const LinearGradient(colors: [_sunset, Color(0xFFFFA000)]),
      boxShadow: [
        BoxShadow(
          color: _sunset.withValues(alpha: 0.35),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: SizedBox(
      width: double.infinity,
      height: 54,
      child: TextButton.icon(
        key: const Key('wear-it-make'),
        onPressed: onPressed,
        icon: const Icon(Icons.checkroom_rounded),
        label: const Text(
          'Make my tee',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        style: TextButton.styleFrom(
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    ),
  );
}
