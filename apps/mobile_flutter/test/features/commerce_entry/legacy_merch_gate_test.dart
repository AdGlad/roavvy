import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/commerce/commerce_flag.dart';
import 'package:mobile_flutter/features/commerce_entry/commerce_entry.dart';
import 'package:shared_models/shared_models.dart';

/// M216: the legacy tee/merch flows are frozen behind ROAVVY_LEGACY_MERCH.
/// With commerce on and the flag off, no legacy screen is reachable; the
/// Signature tees (My tees, pairs, country strips) stay.
void main() {
  Widget host({
    required bool commerce,
    required bool legacy,
    required Widget child,
  }) => ProviderScope(
    overrides: [
      commerceBuildProvider.overrideWithValue(commerce),
      commerceRemoteSwitchProvider.overrideWithValue(true),
      legacyMerchBuildProvider.overrideWithValue(legacy),
    ],
    child: MaterialApp(home: Scaffold(body: child)),
  );

  group('legacyMerchEnabledProvider', () {
    bool read({required bool commerce, required bool legacy}) {
      final c = ProviderContainer(
        overrides: [
          commerceBuildProvider.overrideWithValue(commerce),
          commerceRemoteSwitchProvider.overrideWithValue(true),
          legacyMerchBuildProvider.overrideWithValue(legacy),
        ],
      );
      addTearDown(c.dispose);
      return c.read(legacyMerchEnabledProvider);
    }

    test('needs both commerce and the legacy flag', () {
      expect(read(commerce: true, legacy: true), isTrue);
      expect(read(commerce: true, legacy: false), isFalse);
      expect(read(commerce: false, legacy: true), isFalse);
      expect(read(commerce: false, legacy: false), isFalse);
    });

    test('the build default is off', () {
      expect(kLegacyMerch, isFalse);
    });
  });

  testWidgets('LegacyMerchGate hides its child with the flag off', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        commerce: true,
        legacy: false,
        child: const LegacyMerchGate(child: Text('Design a shirt')),
      ),
    );
    expect(find.text('Design a shirt'), findsNothing);
  });

  testWidgets('LegacyMerchGate shows its child with the flag on', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        commerce: true,
        legacy: true,
        child: const LegacyMerchGate(child: Text('Design a shirt')),
      ),
    );
    expect(find.text('Design a shirt'), findsOneWidget);
  });

  testWidgets('every legacy opener is a no-op with commerce on, flag off', (
    tester,
  ) async {
    final achievement = kAchievements.firstWhere((a) => a.merch != null);
    final openers = <String, void Function(BuildContext)>{
      'achievement': (c) => CommerceEntry.openAchievementMerch(c, achievement),
      'country': (c) => CommerceEntry.openCountryMerch(c),
    };
    // openPulseMerch and openCardPrint go through the same `_pushLegacy`;
    // their arguments need a memory photo / rendered card, so they are
    // covered by the boundary test's call-site rule instead.

    final observer = _PushCounter();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          commerceBuildProvider.overrideWithValue(true),
          commerceRemoteSwitchProvider.overrideWithValue(true),
          legacyMerchBuildProvider.overrideWithValue(false),
        ],
        child: MaterialApp(
          navigatorObservers: [observer],
          home: Scaffold(
            body: Builder(
              builder:
                  (context) => Column(
                    children: [
                      for (final e in openers.entries)
                        TextButton(
                          onPressed: () => e.value(context),
                          child: Text(e.key),
                        ),
                    ],
                  ),
            ),
          ),
        ),
      ),
    );
    final initialPushes = observer.pushes;
    for (final label in openers.keys) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(find.text(label), findsOneWidget, reason: '$label navigated');
    }
    expect(observer.pushes, initialPushes);
  });

  testWidgets('the Shop tab is "Tees" (My tees + cart) with the flag off', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(commerce: true, legacy: false, child: CommerceEntry.shopTab()),
    );
    await tester.pump();
    expect(find.text('Tees'), findsOneWidget);
    expect(find.byKey(const Key('tees-cart')), findsOneWidget);
  });
}

class _PushCounter extends NavigatorObserver {
  int pushes = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushes++;
  }
}
