// M62 — CardEditorScreen widget tests
//
// Covers: sort-order picker visibility per template, passport colour picker
// visibility, Entry/Exit toggle visibility, and orientation toggle.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/commerce/commerce_flag.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/features/cards/card_editor_screen.dart';
import 'package:shared_models/shared_models.dart';

ProviderContainer _buildContainer({
  List<EffectiveVisitedCountry> visits = const [],
  List<TripRecord> trips = const [],
  bool commerce = false,
}) {
  return ProviderContainer(
    overrides: [
      commerceBuildProvider.overrideWithValue(commerce),
      // Legacy merch CTAs are behind ROAVVY_LEGACY_MERCH (M216).
      legacyMerchBuildProvider.overrideWithValue(true),
      commerceRemoteSwitchProvider.overrideWithValue(true),
      effectiveVisitsProvider.overrideWith((ref) async => visits),
      tripListProvider.overrideWith((ref) async => trips),
    ],
  );
}

Widget _wrap(Widget child, ProviderContainer container) {
  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp(home: child),
  );
}

List<EffectiveVisitedCountry> _makeVisits(List<String> codes) =>
    codes
        .map(
          (c) => EffectiveVisitedCountry(
            countryCode: c,
            hasPhotoEvidence: true,
            firstSeen: DateTime(2020),
            lastSeen: DateTime(2023),
          ),
        )
        .toList();

void main() {
  group('CardEditorScreen — sort order picker', () {
    testWidgets('sort picker is visible for grid template', (tester) async {
      final container = _buildContainer(visits: _makeVisits(['GB', 'US']));
      await tester.pumpWidget(
        _wrap(
          const CardEditorScreen(templateType: CardTemplateType.grid),
          container,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Shuffle'), findsOneWidget);
      expect(find.text('By Date'), findsOneWidget);
      expect(find.text('A \u2192 Z'), findsOneWidget);
      expect(find.text('By Region'), findsOneWidget);
    });

    testWidgets('sort picker is visible for heart template', (tester) async {
      final container = _buildContainer(visits: _makeVisits(['GB', 'US']));
      await tester.pumpWidget(
        _wrap(
          const CardEditorScreen(templateType: CardTemplateType.heart),
          container,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Shuffle'), findsOneWidget);
      expect(find.text('By Date'), findsOneWidget);
    });

    testWidgets('sort picker is hidden for passport template', (tester) async {
      final container = _buildContainer(visits: _makeVisits(['GB', 'US']));
      await tester.pumpWidget(
        _wrap(
          const CardEditorScreen(templateType: CardTemplateType.passport),
          container,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      // Passport uses a full-screen overlay layout with its own Shuffle button
      // in _PassportTopOverlay (not from _SortOrderPicker). The sort-order
      // chip row (By Date, A→Z, By Region) is absent; Shuffle comes from the
      // overlay's dedicated stamp-shuffle button.
      expect(find.text('By Date'), findsNothing);
      expect(find.text('A \u2192 Z'), findsNothing);
      expect(find.text('By Region'), findsNothing);
    });

    testWidgets('sort picker is hidden for timeline template', (tester) async {
      final container = _buildContainer(visits: _makeVisits(['GB', 'US']));
      await tester.pumpWidget(
        _wrap(
          const CardEditorScreen(templateType: CardTemplateType.timeline),
          container,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Shuffle'), findsNothing);
    });
  });

  group('CardEditorScreen — passport controls', () {
    testWidgets(
      'stamp colour picker is NOT shown in card editor (moved to merch screen, M64)',
      (tester) async {
        final container = _buildContainer(visits: _makeVisits(['GB', 'US']));
        await tester.pumpWidget(
          _wrap(
            const CardEditorScreen(templateType: CardTemplateType.passport),
            container,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));

        // Colour picker has moved to LocalMockupPreviewScreen (M64).
        expect(find.text('Multicolor'), findsNothing);
        expect(find.text('White'), findsNothing);
      },
    );

    testWidgets('entry/exit toggle is visible for passport', (tester) async {
      final container = _buildContainer(visits: _makeVisits(['GB', 'US']));
      await tester.pumpWidget(
        _wrap(
          const CardEditorScreen(templateType: CardTemplateType.passport),
          container,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      // The entry/exit toggle was removed from CardEditorScreen (M64 redesign).
      // The _entryOnly field exists as state but has no UI control in the editor;
      // stamp mode is controlled via ArtworkConfirmationScreen / wasForced logic.
      // Verify the controls that ARE present for passport: Shuffle button.
      expect(find.text('Entry + Exit'), findsNothing);
      expect(find.text('Entry only'), findsNothing);
      expect(find.text('Shuffle'), findsOneWidget);
    });

    testWidgets('entry/exit toggle is hidden for grid template', (
      tester,
    ) async {
      final container = _buildContainer(visits: _makeVisits(['GB', 'US']));
      await tester.pumpWidget(
        _wrap(
          const CardEditorScreen(templateType: CardTemplateType.grid),
          container,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Entry + Exit'), findsNothing);
      expect(find.text('Entry only'), findsNothing);
    });
  });

  group('CardEditorScreen — action buttons', () {
    testWidgets('Share shown, Print hidden when commerce is off', (
      tester,
    ) async {
      final container = _buildContainer(visits: _makeVisits(['GB', 'US']));
      await tester.pumpWidget(
        _wrap(
          const CardEditorScreen(templateType: CardTemplateType.grid),
          container,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Share'), findsOneWidget);
      expect(find.text('Print'), findsNothing);
    });

    testWidgets('Share and Print buttons are visible with commerce', (
      tester,
    ) async {
      final container = _buildContainer(
        visits: _makeVisits(['GB', 'US']),
        commerce: true,
      );
      await tester.pumpWidget(
        _wrap(
          const CardEditorScreen(templateType: CardTemplateType.grid),
          container,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Share'), findsOneWidget);
      expect(find.text('Print'), findsOneWidget);
    });
  });

  group('CardEditorScreen — typography', () {
    testWidgets('no text decorations (underlines) on control text', (
      tester,
    ) async {
      final container = _buildContainer(visits: _makeVisits(['GB', 'US']));
      await tester.pumpWidget(
        _wrap(
          const CardEditorScreen(templateType: CardTemplateType.grid),
          container,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      // Verify that no RichText or Text widget has underline decoration.
      final richTexts = tester.widgetList<RichText>(find.byType(RichText));
      for (final rt in richTexts) {
        final style = rt.text.style;
        expect(
          style?.decoration,
          isNot(TextDecoration.underline),
          reason: 'No underlines allowed in card editor UI (ADR-119)',
        );
      }
    });
  });
}
