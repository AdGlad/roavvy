import 'dart:io';

import 'package:design_forge/design_forge.dart';
import 'package:design_lab/flag_source.dart';
import 'package:design_lab/render_service.dart';
import 'package:design_lab/signature/signature_io.dart';
import 'package:design_lab/signature/signature_screen.dart';
import 'package:design_lab/signature/signature_sweep.dart';
import 'package:flutter/material.dart' hide Orientation;
import 'package:flutter_test/flutter_test.dart';

/// M240 — the Lab's country-list picker, sheets and CLI keys for group
/// packs (two-country designs that take any number of countries).

/// A test-only pair pack (a duo layout).
SignatureRecipe _pairPack() {
  final json =
      DesignRecipe(
          seed: 1,
          content: RecipeContent(flags: [FlagRef('us'), FlagRef('co')]),
          composition: const Composition(
            family: DesignFamily.duoBlend,
            orientation: Orientation.portrait,
          ),
        ).toJson()
        ..remove('recipeId')
        ..remove('provenance');
  RecipePath('content.flags.0.code').write(json, '{{countryA}}');
  RecipePath('content.flags.1.code').write(json, '{{countryB}}');
  return SignatureRecipe(
    id: 'test_pair',
    title: 'Test Group',
    version: 1,
    status: SignatureStatus.draft,
    base: json,
    countries: 2,
    samplePairs: const ['us+co', 'fr+it'],
  );
}

/// [_pairPack] converted to a group pack.
SignatureRecipe _groupPack({int max = 4, List<String>? sampleLists}) =>
    _pairPack().asGroupPack(maxCountries: max, sampleLists: sampleLists);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('group sheets', () {
    test('32 sample pairs, then two lists for each count 3..max', () {
      final keys = SignatureSweep.listKeysFor(_groupPack(sampleLists: []));
      expect(keys.length, 32 + 2 * 2);
      expect(keys.take(32), [
        for (final p in SignatureSweep.defaultSamplePairs)
          p.replaceAll('+', ','),
      ]);
      expect(keys.skip(32), [
        'fr,jp,us',
        'id,mc,np',
        'fr,jp,us,br',
        'id,mc,np,mx',
      ]);
      // Deterministic.
      expect(SignatureSweep.listKeysFor(_groupPack(sampleLists: [])), keys);
    });

    test('a group pack capped at 2 keeps the pairs only', () {
      final keys = SignatureSweep.listKeysFor(
        _groupPack(max: 2, sampleLists: []),
      );
      expect(keys.length, 32);
    });

    test('the mixed list tops up from the traveller order past its end', () {
      final keys = SignatureSweep.groupSampleKeys(24);
      final mixed = SignatureList.parse(keys[1]);
      expect(mixed.length, 24);
      expect(mixed.codes.take(3), ['id', 'mc', 'np']);
      expect(mixed.codes.toSet().length, 24);
    });

    test('group and pair keys', () {
      final p = _groupPack();
      expect(SignatureSweep.isPairKey(p, 'us,co'), isTrue);
      expect(SignatureSweep.isGroupKey(p, 'us,co'), isFalse);
      expect(SignatureSweep.isGroupKey(p, 'us,co,fr'), isTrue);
      expect(SignatureSweep.reversedKey('gr,it,es'), 'es,it,gr');
      expect(SignatureSweep.swappedKey(p, 'us,co'), 'co,us');
    });
  });

  group('CLI keys', () {
    final p = _groupPack(max: 4, sampleLists: []);
    test('GROUPS= lists, any count within bounds', () {
      expect(
        SignatureSweep.cliKeys(p, {'GROUPS': 'gr,it,es; US,co,mx,br'}, []),
        ['gr,it,es', 'us,co,mx,br'],
      );
    });
    test('LISTS= and PAIRS= still work for a group pack', () {
      expect(SignatureSweep.cliKeys(p, {'LISTS': 'gr,it;fr,jp,us'}, []), [
        'gr,it',
        'fr,jp,us',
      ]);
      expect(SignatureSweep.cliKeys(p, {'PAIRS': 'us+co,fr+it'}, []), [
        'us,co',
        'fr,it',
      ]);
    });
    test('a list outside the bounds is refused', () {
      expect(
        () => SignatureSweep.cliKeys(p, {'GROUPS': 'gr,it,es,fr,de'}, []),
        throwsArgumentError,
      );
      expect(
        () => SignatureSweep.cliKeys(p, {'GROUPS': 'gr'}, []),
        throwsArgumentError,
      );
    });
    test('defaults: the sheet keys; pair and single packs unchanged', () {
      expect(
        SignatureSweep.cliKeys(p, const {}, []),
        SignatureSweep.listKeysFor(p),
      );
      expect(SignatureSweep.cliKeys(_pairPack(), {'PAIRS': 'us+co'}, []), [
        'us+co',
      ]);
      final single = SignatureList.parse('us,jp').codes;
      expect(
        SignatureSweep.cliKeys(
          SignaturePackCodec.decode(
            File(
              '../../packages/design_studio/assets/signature/torn_flag.pack.json',
            ).readAsStringSync(),
          ),
          {'COUNTRIES': 'US, jp'},
          [],
        ),
        single,
      );
    });
  });

  testWidgets('a group pack: country-list picker, reverse, show and QA', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(2600, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tmp = Directory.systemTemp.createTempSync('signature_group');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final io = SignatureIO(tmp)..save(_groupPack(sampleLists: ['us,co']));
    final service = RenderService(FlagSource.locate()!.resolver());
    final key = GlobalKey<SignatureScreenState>();
    await tester.pumpWidget(
      MaterialApp(
        home: SignatureScreen(
          key: key,
          service: service,
          io: io,
          initialPack: 'test_pair',
          codes: const ['us', 'co', 'fr', 'it', 'jp'],
          countryNames: const {
            'us': 'United States',
            'co': 'Colombia',
            'fr': 'France',
            'it': 'Italy',
            'jp': 'Japan',
          },
          sweepLongSide: 120,
        ),
      ),
    );
    Future<void> settle(int n) async {
      for (var i = 0; i < 600; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump();
        final s = key.currentState!;
        if (!s.isSweeping && s.cells.length == n) return;
      }
    }

    await settle(1);
    final state = key.currentState!;
    expect(state.keys, ['us,co']);
    // The list picker replaces the A/B picker.
    expect(find.byKey(const ValueKey('pair-a')), findsNothing);
    expect(find.byKey(const ValueKey('group-show')), findsOneWidget);
    expect(state.group, ['us', 'co']);

    // Add from the searchable dropdown.
    await tester.tap(find.byKey(const ValueKey('group-add')));
    await tester.pump();
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('group-add')),
        matching: find.byType(TextField),
      ),
      'fra',
    );
    await tester.pump();
    await tester.tap(find.text('FR France').last);
    await tester.pump();
    expect(state.group, ['us', 'co', 'fr']);

    // Reverse, move, remove.
    await tester.tap(find.byKey(const ValueKey('group-reverse')));
    await tester.pump();
    expect(state.group, ['fr', 'co', 'us']);
    await tester.tap(find.byKey(const ValueKey('group-down-0')));
    await tester.pump();
    expect(state.group, ['co', 'fr', 'us']);
    await tester.tap(find.byKey(const ValueKey('group-up-2')));
    await tester.pump();
    expect(state.group, ['co', 'us', 'fr']);
    await tester.tap(find.byKey(const ValueKey('group-remove-1')));
    await tester.pump();
    expect(state.group, ['co', 'fr']);

    // Up to the pack's maximum (4).
    state
      ..addToGroup('jp')
      ..addToGroup('it')
      ..addToGroup('us');
    await tester.pump();
    expect(state.group, ['co', 'fr', 'jp', 'it']);

    await tester.tap(find.byKey(const ValueKey('group-show')));
    await tester.pump();
    await settle(2);
    expect(state.keys, ['us,co', 'co,fr,jp,it']);
    expect(state.selected, 'co,fr,jp,it');
    final metrics = state.cells['co,fr,jp,it']!.report.metrics;
    expect((metrics['group'] as Map)['count'], 4);

    // Reverse order from the inspector.
    await tester.tap(find.byKey(const ValueKey('inspect-reverse')));
    await tester.pump();
    await settle(3);
    expect(state.selected, 'it,jp,fr,co');
    expect(state.group, ['it', 'jp', 'fr', 'co']);

    // Two countries keep the pair swap.
    state.showPair('jp', 'fr');
    await tester.pump();
    await settle(4);
    expect(state.selected, 'jp,fr');
    expect(find.byKey(const ValueKey('inspect-reverse')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('inspect-swap')));
    await tester.pump();
    await settle(5);
    expect(state.selected, 'fr,jp');

    // Outside the bounds: refused.
    state.showList(['us']);
    await tester.pump();
    expect(state.keys.length, 5);
    await tester.pump(const Duration(seconds: 5));
  });
}
